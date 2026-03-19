/**
 * @file Firebase Cloud Messaging (FCM) hook and provider for push notifications.
 *
 * Handles the full push-notification lifecycle:
 * - Service worker registration and activation wait
 * - FCM token acquisition with retry logic
 * - Backend token registration via the REST API
 * - Foreground message listening with browser Notification display
 * - Token re-registration and cleanup
 *
 * Exports:
 * - {@link FCMProvider} — context provider (wraps the app)
 * - {@link useFCM} — hook to read FCM state and trigger permission / re-registration
 */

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

/** VAPID public key for requesting FCM tokens. */
const VAPID_KEY = import.meta.env.VITE_FIREBASE_VAPID_KEY || "";

/** Retry delays (ms) for token registration attempts. */
const TOKEN_REGISTRATION_RETRY_DELAYS_MS = [0, 1200, 3000] as const;

/** Result of a single `registerFCMToken` call. */
interface RegisterTokenResult {
  /** Whether the token was successfully obtained and registered on the backend. */
  success: boolean;
  /** The FCM token string, or null on failure. */
  token: string | null;
  /** When true, the caller should clear stored state and retry after re-login. */
  shouldClear?: boolean;
  /** The error that caused the failure, if any. */
  error?: unknown;
}

/** Public API exposed by the FCM context. */
interface FCMContextValue {
  /** Current browser notification permission state. */
  permissionState: NotificationPermission;
  /** Prompt the user for notification permission and register the FCM token. */
  requestPermission: () => Promise<boolean>;
  /** Delete the current token and obtain a fresh one. */
  reRegister: () => Promise<boolean>;
  /** Whether a token has been successfully registered with the backend. */
  isRegistered: boolean;
  /** Whether FCM is supported in this browser environment. */
  isSupported: boolean;
  /** Truncated preview of the current FCM token (for debugging). */
  currentToken: string | null;
}

const FCMContext = createContext<FCMContextValue | null>(null);

/** Safely read the current `Notification.permission`, returning `"denied"` when unsupported. */
function getPermissionState(): NotificationPermission {
  if (typeof Notification === "undefined") return "denied";
  return Notification.permission;
}

/**
 * Determine whether a token registration error is transient and worth retrying.
 * Matches against common network / service-worker failure messages.
 */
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

/** Resolve after `ms` milliseconds using `setTimeout`. */
function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => {
    window.setTimeout(resolve, ms);
  });
}

/**
 * Wait until a service worker registration has an `active` worker.
 *
 * If the worker is still installing, listens for `statechange` events until
 * it reaches the `activated` state or becomes `redundant`.
 */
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

/**
 * Build the URL for the Firebase messaging service worker, appending the
 * Firebase config as query parameters so the worker can initialise the SDK
 * without importing shared modules.
 */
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
      url.searchParams.set(key, value);
    }
  }

  return url.toString();
}

/**
 * Register the FCM push token with the backend, retrying on transient errors.
 *
 * Steps:
 * 1. Register the Firebase messaging service worker
 * 2. Obtain an FCM token using the VAPID key
 * 3. PUT the token to `/auth/device-token` on the backend
 *
 * @param maxAttempts - Maximum number of registration attempts (default: 3).
 * @returns A {@link RegisterTokenResult} indicating success, the token, and any error.
 */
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

/**
 * Core controller hook for FCM state management.
 *
 * Manages permission synchronisation, token registration lifecycle,
 * foreground message listening (with browser notification display),
 * and React Query cache invalidation on incoming notifications.
 */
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
      currentToken: currentToken ? currentToken.substring(0, 20) + "..." : null,
    }),
    [currentToken, isRegistered, isSupported, permissionState, reRegister, requestPermission],
  );
}

/**
 * Context provider that initialises FCM state and exposes it to descendants.
 *
 * @param props.children - Application subtree that needs access to FCM context.
 */
export function FCMProvider({ children }: { children: ReactNode }) {
  const value = useFCMController();
  return createElement(FCMContext.Provider, { value }, children);
}

/**
 * Hook to consume the FCM context.
 *
 * @returns The current {@link FCMContextValue}.
 * @throws If called outside of an {@link FCMProvider}.
 */
export function useFCM(): FCMContextValue {
  const ctx = useContext(FCMContext);
  if (!ctx) {
    throw new Error("useFCM must be used within FCMProvider");
  }
  return ctx;
}
