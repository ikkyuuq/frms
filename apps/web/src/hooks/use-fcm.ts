import {
  createElement,
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useState,
  type ReactNode,
} from "react";
import { messaging, getToken, onMessage, deleteToken } from "@/config/firebase";
import { apiFetch } from "@/config/api";
import { useAuth } from "./use-auth";
import { useQueryClient } from "@tanstack/react-query";
import { getPushInstallationId } from "@/lib/push-installation";

const VAPID_KEY = import.meta.env.VITE_FIREBASE_VAPID_KEY || "";
const TOKEN_REGISTRATION_RETRY_DELAYS_MS = [0, 1200, 3000] as const;

interface RegisterTokenResult {
  success: boolean;
  token: string | null;
  shouldClear?: boolean;
  error?: unknown;
}

interface FCMContextValue {
  permissionState: NotificationPermission;
  requestPermission: () => Promise<boolean>;
  reRegister: () => Promise<boolean>;
  isRegistered: boolean;
  isSupported: boolean;
  currentToken: string | null;
}

const FCMContext = createContext<FCMContextValue | null>(null);

function getPermissionState(): NotificationPermission {
  if (typeof Notification === "undefined") return "denied";
  return Notification.permission;
}

function isRetryableRegistrationError(error: unknown): boolean {
  const message = error instanceof Error ? error.message.toLowerCase() : String(error).toLowerCase();

  return (
    message.includes("network") ||
    message.includes("timeout") ||
    message.includes("unavailable") ||
    message.includes("service-worker") ||
    message.includes("messaging/unknown")
  );
}

function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => {
    window.setTimeout(resolve, ms);
  });
}

async function waitForActiveServiceWorker(sw: ServiceWorkerRegistration): Promise<void> {
  if (sw.active) {
    return;
  }

  if (sw.installing) {
    await new Promise<void>((resolve, reject) => {
      const worker = sw.installing;
      if (!worker) {
        resolve();
        return;
      }

      const onStateChange = () => {
        if (worker.state === "activated") {
          worker.removeEventListener("statechange", onStateChange);
          resolve();
        } else if (worker.state === "redundant") {
          worker.removeEventListener("statechange", onStateChange);
          reject(new Error("Service worker became redundant before activation"));
        }
      };

      worker.addEventListener("statechange", onStateChange);
    });
  }

  await navigator.serviceWorker.ready;
}

function buildMessagingServiceWorkerURL() {
  const url = new URL("/firebase-messaging-sw.js", window.location.origin);
  const config = {
    apiKey: import.meta.env.VITE_FIREBASE_API_KEY || "",
    authDomain: import.meta.env.VITE_FIREBASE_AUTH_DOMAIN || "",
    projectId: import.meta.env.VITE_FIREBASE_PROJECT_ID || "",
    storageBucket: import.meta.env.VITE_FIREBASE_STORAGE_BUCKET || "",
    messagingSenderId: import.meta.env.VITE_FIREBASE_MESSAGING_SENDER_ID || "",
    appId: import.meta.env.VITE_FIREBASE_APP_ID || "",
  };

  for (const [key, value] of Object.entries(config)) {
    if (value) {
      // Pass config via query params so the static worker can bootstrap Firebase
      // without bundling environment-specific values at build time.
      url.searchParams.set(key, value);
    }
  }

  return url.toString();
}

async function registerFCMToken(maxAttempts = TOKEN_REGISTRATION_RETRY_DELAYS_MS.length): Promise<RegisterTokenResult> {
  if (!messaging) return { success: false, token: null };
  if (!("serviceWorker" in navigator)) return { success: false, token: null };
  if (getPermissionState() !== "granted") return { success: false, token: null };
  if (!VAPID_KEY) {
    console.error("FCM: Missing VITE_FIREBASE_VAPID_KEY, cannot request token");
    return { success: false, token: null };
  }

  let lastError: unknown;

  for (let attempt = 0; attempt < maxAttempts; attempt += 1) {
    const delay = TOKEN_REGISTRATION_RETRY_DELAYS_MS[attempt] ?? TOKEN_REGISTRATION_RETRY_DELAYS_MS.at(-1) ?? 0;
    if (delay > 0) {
      await sleep(delay);
    }

    try {
      // Always register before getToken to avoid races where messaging asks for
      // a worker that is still installing.
      const sw = await navigator.serviceWorker.register(buildMessagingServiceWorkerURL());
      await waitForActiveServiceWorker(sw);

      const token = await getToken(messaging, {
        vapidKey: VAPID_KEY,
        serviceWorkerRegistration: sw,
      });

      if (!token) {
        throw new Error("FCM token response was empty");
      }

      try {
        const installationId = getPushInstallationId();

        await apiFetch("/auth/device-token", {
          method: "PUT",
          body: JSON.stringify({
            token,
            installation_id: installationId,
            platform: "web",
            app_version: import.meta.env.VITE_APP_VERSION || "dev",
          }),
        });

        console.log("FCM: Token registered successfully:", token.substring(0, 20) + "...");
        return { success: true, token };
      } catch (error: unknown) {
        if (
          error instanceof Error &&
          (error.message.includes("user not found") || error.message.includes("404"))
        ) {
          // Token belongs to a stale auth session; caller can clear local state
          // and retry once identity is re-established.
          console.warn("FCM: Server rejected token (user not found), will retry after re-login");
          return { success: false, token: null, shouldClear: true };
        }

        throw error;
      }
    } catch (error) {
      lastError = error;
      const shouldRetry = attempt < maxAttempts - 1 && isRetryableRegistrationError(error);
      if (!shouldRetry) {
        break;
      }
      console.warn(`FCM: Registration attempt ${attempt + 1} failed, retrying`, error);
    }
  }

  console.error("FCM: Registration failed:", lastError);
  return { success: false, token: null, error: lastError };
}

function useFCMController(): FCMContextValue {
  const { user } = useAuth();
  const qc = useQueryClient();
  const [isRegistered, setIsRegistered] = useState(false);
  const [permissionState, setPermissionState] = useState<NotificationPermission>(getPermissionState());
  const [currentToken, setCurrentToken] = useState<string | null>(null);
  const isSupported = !!messaging && typeof Notification !== "undefined" && "serviceWorker" in navigator;

  useEffect(() => {
    const syncPermission = () => {
      setPermissionState(getPermissionState());
    };

    syncPermission();
    window.addEventListener("focus", syncPermission);
    document.addEventListener("visibilitychange", syncPermission);

    return () => {
      window.removeEventListener("focus", syncPermission);
      document.removeEventListener("visibilitychange", syncPermission);
    };
  }, []);

  useEffect(() => {
    if (!user?.id || !isSupported || permissionState !== "granted") {
      return;
    }

    let cancelled = false;

    const attemptRegistration = async () => {
      const result = await registerFCMToken();
      // Effect can unmount on logout/navigation while registration is in flight.
      if (cancelled) return;

      if (result.success && result.token) {
        setIsRegistered(true);
        setCurrentToken(result.token);
      } else if (result.shouldClear) {
        console.warn("FCM: Token rejected by server, will retry");
        setIsRegistered(false);
        setCurrentToken(null);
      } else {
        setIsRegistered(false);
      }
    };

    attemptRegistration();
    return () => {
      cancelled = true;
    };
  }, [isSupported, permissionState, user?.id]);

  const requestPermission = useCallback(async () => {
    if (!isSupported) return false;

    try {
      const permission = await Notification.requestPermission();
      setPermissionState(permission);

      if (permission === "granted") {
        const result = await registerFCMToken();
        if (result.success) {
          setIsRegistered(true);
          setCurrentToken(result.token);
        } else {
          setIsRegistered(false);
        }
        return result.success;
      }

      setIsRegistered(false);
      return false;
    } catch (err) {
      console.error("FCM: Permission request failed", err);
      return false;
    }
  }, [isSupported]);

  const reRegister = useCallback(async () => {
    if (!isSupported || !messaging) return false;

    try {
      let permission = getPermissionState();
      if (permission === "default") {
        permission = await Notification.requestPermission();
      }

      setPermissionState(permission);
      if (permission !== "granted") {
        console.warn("FCM: Cannot re-register token without notification permission");
        setIsRegistered(false);
        return false;
      }

      await deleteToken(messaging);
      setCurrentToken(null);
      setIsRegistered(false);
      // Force fresh token issuance so backend can rotate endpoint records when
      // browser push credentials change.
      console.log("FCM: Old token deleted, requesting new token...");

      const result = await registerFCMToken();
      if (result.success) {
        setIsRegistered(true);
        setCurrentToken(result.token);
        console.log("FCM: New token registered successfully");
      } else {
        setIsRegistered(false);
      }

      return result.success;
    } catch (err) {
      console.error("FCM: Re-registration failed", err);
      return false;
    }
  }, [isSupported]);

  useEffect(() => {
    if (!isSupported || !messaging) return;

    const unsub = onMessage(messaging, (payload) => {
      console.log("FCM: Foreground message received", payload);

      qc.invalidateQueries({ queryKey: ["notifications"] });
      qc.invalidateQueries({ queryKey: ["notifications", "unread-count"] });

      if (getPermissionState() === "granted" && payload.notification) {
        try {
          // Browser notification is only shown in foreground; background delivery
          // is handled by the service worker notification handler.
          new Notification(payload.notification.title || "FRMS Alert", {
            body: payload.notification.body || "",
            icon: "/frms-logo.png",
            tag: payload.messageId || undefined,
          });
        } catch (e) {
          console.error("FCM: Failed to show notification", e);
        }
      }
    });

    return () => unsub();
  }, [isSupported, qc]);

  return useMemo(
    () => ({
      permissionState,
      requestPermission,
      reRegister,
      isRegistered,
      isSupported,
      // Expose masked token only; full token stays internal to reduce accidental
      // leakage in UI/debug surfaces.
      currentToken: currentToken ? currentToken.substring(0, 20) + "..." : null,
    }),
    [currentToken, isRegistered, isSupported, permissionState, reRegister, requestPermission],
  );
}

export function FCMProvider({ children }: { children: ReactNode }) {
  const value = useFCMController();
  return createElement(FCMContext.Provider, { value }, children);
}

export function useFCM(): FCMContextValue {
  const ctx = useContext(FCMContext);
  if (!ctx) {
    throw new Error("useFCM must be used within FCMProvider");
  }
  return ctx;
}
