import { useEffect, useCallback, useState } from "react";
import { messaging, getToken, onMessage, deleteToken } from "@/config/firebase";
import { apiFetch } from "@/config/api";
import { useAuth } from "./use-auth";
import { useQueryClient } from "@tanstack/react-query";

const VAPID_KEY = import.meta.env.VITE_FIREBASE_VAPID_KEY || "";

async function registerFCMToken() {
  if (!messaging) return { success: false, token: null };

  try {
    const sw = await navigator.serviceWorker.register(
      "/firebase-messaging-sw.js",
    );

    const token = await getToken(messaging, {
      vapidKey: VAPID_KEY,
      serviceWorkerRegistration: sw,
    });

    if (token) {
      try {
        // Register with backend - apiFetch throws on error
        await apiFetch("/auth/device-token", {
          method: "PUT",
          body: JSON.stringify({ device_token: token }),
        });
        
        console.log("FCM: Token registered successfully:", token.substring(0, 20) + "...");
        return { success: true, token };
      } catch (err: any) {
        // If server rejects the token (e.g., user was recreated), handle gracefully
        if (err.message?.includes("user not found") || err.message?.includes("404")) {
          console.warn("FCM: Server rejected token (user not found), will retry after re-login");
          return { success: false, token: null, shouldClear: true };
        }
        throw err;
      }
    }
    
    return { success: false, token: null };
  } catch (err) {
    console.error("FCM: Registration failed:", err);
    return { success: false, token: null, error: err };
  }
}

export function useFCM() {
  const { user } = useAuth();
  const qc = useQueryClient();
  const [isRegistered, setIsRegistered] = useState(false);
  const [permissionState, setPermissionState] = useState<NotificationPermission>(
    typeof Notification !== "undefined" ? Notification.permission : "denied",
  );
  const [currentToken, setCurrentToken] = useState<string | null>(null);

  // Auto-register when user changes or on initial load
  useEffect(() => {
    if (!user || !messaging) return;
    if (Notification.permission !== "granted") return;
    
    // Always try to register when user changes - handles cases where 
    // token was cleared on server but browser still has it
    const attemptRegistration = async () => {
      const result = await registerFCMToken();
      if (result.success && result.token) {
        setIsRegistered(true);
        setCurrentToken(result.token);
      } else if (result.shouldClear) {
        // Token was rejected by server, clear it and will retry on next login
        console.warn("FCM: Token rejected by server, will retry");
        setIsRegistered(false);
        setCurrentToken(null);
      }
    };

    attemptRegistration();
  }, [user?.id]); // Re-run when user ID changes

  // User-triggered permission request
  const requestPermission = useCallback(async () => {
    if (!messaging) return false;
    try {
      const permission = await Notification.requestPermission();
      setPermissionState(permission);
      
      if (permission === "granted") {
        const result = await registerFCMToken();
        if (result.success) {
          setIsRegistered(true);
          setCurrentToken(result.token);
        }
        return result.success;
      }
      return false;
    } catch (err) {
      console.error("FCM: Permission request failed", err);
      return false;
    }
  }, []);

  // Manual re-registration (useful after database wipe)
  const reRegister = useCallback(async () => {
    if (!messaging) return false;
    
    try {
      // Delete old token and get a fresh one
      await deleteToken(messaging);
      setCurrentToken(null);
      setIsRegistered(false);
      console.log("FCM: Old token deleted, requesting new token...");
      
      // Get new token
      const result = await registerFCMToken();
      if (result.success) {
        setIsRegistered(true);
        setCurrentToken(result.token);
        console.log("FCM: New token registered successfully");
      }
      return result.success;
    } catch (err) {
      console.error("FCM: Re-registration failed", err);
      return false;
    }
  }, []);

  // Listen for foreground messages
  useEffect(() => {
    if (!messaging) return;

    const unsub = onMessage(messaging, (payload) => {
      console.log("FCM: Foreground message received", payload);

      // Invalidate notification queries to refresh UI
      qc.invalidateQueries({ queryKey: ["notifications"] });
      qc.invalidateQueries({ queryKey: ["notifications", "unread-count"] });

      // Show notification if permission granted
      if (Notification.permission === "granted" && payload.notification) {
        try {
          new Notification(payload.notification.title || "FMS Alert", {
            body: payload.notification.body || "",
            icon: "/vite.svg",
            tag: payload.messageId || undefined, // Prevent duplicate notifications
          });
        } catch (e) {
          console.error("FCM: Failed to show notification", e);
        }
      }
    });

    return () => unsub();
  }, [qc]);

  return {
    permissionState,
    requestPermission,
    reRegister,
    isRegistered,
    isSupported: !!messaging,
    currentToken: currentToken?.substring(0, 20) + "..." || null, // For debugging
  };
}
