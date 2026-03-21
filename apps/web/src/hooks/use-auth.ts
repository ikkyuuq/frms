import { useState, useEffect, useCallback, createContext, useContext } from "react";
import {
  onAuthStateChanged,
  signInWithPopup,
  signInWithEmailAndPassword,
  createUserWithEmailAndPassword,
  signInWithPhoneNumber,
  RecaptchaVerifier,
  type ConfirmationResult,
  signOut as firebaseSignOut,
  type User as FirebaseUser,
} from "firebase/auth";
import { auth, googleProvider, facebookProvider, messaging, deleteToken } from "@/config/firebase";
import { apiFetch } from "@/config/api";
import { authService } from "@/services/auth";
import type { User } from "@/types/user";
import { getPushInstallationId } from "@/lib/push-installation";

interface AuthState {
  firebaseUser: FirebaseUser | null;
  user: User | null;
  loading: boolean;
  error: string | null;
}

interface AuthContextType extends AuthState {
  signInWithGoogle: () => Promise<void>;
  signInWithFacebook: () => Promise<void>;
  signInWithEmail: (email: string, password: string) => Promise<void>;
  registerWithEmail: (email: string, password: string) => Promise<void>;
  startPhoneSignIn: (
    phoneNumber: string,
    verifier: RecaptchaVerifier,
  ) => Promise<ConfirmationResult>;
  confirmPhoneCode: (confirmation: ConfirmationResult, code: string) => Promise<void>;
  signOut: () => Promise<void>;
  refreshUser: () => Promise<void>;
}

export const AuthContext = createContext<AuthContextType | null>(null);

export function useAuthProvider(): AuthContextType {
  const [state, setState] = useState<AuthState>({
    firebaseUser: null,
    user: null,
    loading: true,
    error: null,
  });

  const syncWithBackend = useCallback(async (fbUser: FirebaseUser) => {
    try {
      const token = await fbUser.getIdToken();
      // Backend sync resolves role/profile metadata not present in Firebase ID token.
      const user = await authService.loginWithFirebase(token);
      setState((s) => ({ ...s, user, loading: false, error: null }));
    } catch (err) {
      setState((s) => ({
        ...s,
        loading: false,
        error: err instanceof Error ? err.message : "Sync failed",
      }));
    }
  }, []);

  useEffect(() => {
    const unsub = onAuthStateChanged(auth, async (fbUser) => {
      if (fbUser) {
        // Keep Firebase user immediately so UI can render verification gates while
        // backend profile sync is still in flight.
        setState((s) => ({ ...s, firebaseUser: fbUser, loading: true }));
        await syncWithBackend(fbUser);
      } else {
        setState({
          firebaseUser: null,
          user: null,
          loading: false,
          error: null,
        });
      }
    });
    return unsub;
  }, [syncWithBackend]);

  const signInWithGoogle = useCallback(async () => {
    setState((s) => ({ ...s, loading: true, error: null }));
    try {
      await signInWithPopup(auth, googleProvider);
    } catch (err) {
      setState((s) => ({
        ...s,
        loading: false,
        error: err instanceof Error ? err.message : "Google sign-in failed",
      }));
    }
  }, []);

  const signInWithFacebook = useCallback(async () => {
    setState((s) => ({ ...s, loading: true, error: null }));
    try {
      await signInWithPopup(auth, facebookProvider);
    } catch (err) {
      setState((s) => ({
        ...s,
        loading: false,
        error: err instanceof Error ? err.message : "Facebook sign-in failed",
      }));
    }
  }, []);

  const signInWithEmail = useCallback(
    async (email: string, password: string) => {
      setState((s) => ({ ...s, loading: true, error: null }));
      try {
        await signInWithEmailAndPassword(auth, email, password);
      } catch (err) {
        setState((s) => ({
          ...s,
          loading: false,
          error: err instanceof Error ? err.message : "Sign-in failed",
        }));
      }
    },
    [],
  );

  const registerWithEmail = useCallback(
    async (email: string, password: string) => {
      setState((s) => ({ ...s, loading: true, error: null }));
      try {
        await createUserWithEmailAndPassword(auth, email, password);
      } catch (err) {
        setState((s) => ({
          ...s,
          loading: false,
          error: err instanceof Error ? err.message : "Registration failed",
        }));
      }
    },
    [],
  );

  const startPhoneSignIn = useCallback(
    async (phoneNumber: string, verifier: RecaptchaVerifier) => {
      setState((s) => ({ ...s, loading: true, error: null }));
      try {
        const confirmation = await signInWithPhoneNumber(auth, phoneNumber, verifier);
        setState((s) => ({ ...s, loading: false, error: null }));
        return confirmation;
      } catch (err) {
        setState((s) => ({
          ...s,
          loading: false,
          error: err instanceof Error ? err.message : "Phone sign-in failed",
        }));
        throw err;
      }
    },
    [],
  );

  const confirmPhoneCode = useCallback(async (confirmation: ConfirmationResult, code: string) => {
    setState((s) => ({ ...s, loading: true, error: null }));
    try {
      await confirmation.confirm(code);
    } catch (err) {
      setState((s) => ({
        ...s,
        loading: false,
        error: err instanceof Error ? err.message : "Code verification failed",
      }));
      throw err;
    }
  }, []);

  const signOut = useCallback(async () => {
    try {
      // Delete FCM token from backend first
      if (messaging) {
        try {
          // Delete token from backend
          // Do this before Firebase sign-out so the request still carries a
          // valid bearer token for endpoint ownership checks.
          await apiFetch("/auth/device-token", {
            method: "DELETE",
            body: JSON.stringify({
              installation_id: getPushInstallationId(),
              platform: "web",
            }),
          });
          console.log("FCM: Token deleted from backend");
        } catch (err) {
          console.warn("FCM: Failed to delete token from backend, continuing logout", err);
        }

        try {
          // Delete token from Firebase
          await deleteToken(messaging);
          console.log("FCM: Token deleted from Firebase");
        } catch (err) {
          console.warn("FCM: Failed to delete token from Firebase, continuing logout", err);
        }
      }
    } finally {
      // Always sign out even if FCM deletion fails
      await firebaseSignOut(auth);
      setState({
        firebaseUser: null,
        user: null,
        loading: false,
        error: null,
      });
    }
  }, []);

  const refreshUser = useCallback(async () => {
    try {
      const user = await authService.getMe();
      setState((s) => ({ ...s, user }));
    } catch {
      // Best-effort refresh should never interrupt current session interactions.
    }
  }, []);

  return {
    ...state,
    signInWithGoogle,
    signInWithFacebook,
    signInWithEmail,
    registerWithEmail,
    startPhoneSignIn,
    confirmPhoneCode,
    signOut,
    refreshUser,
  };
}

export function useAuth(): AuthContextType {
  const ctx = useContext(AuthContext);
  if (!ctx) throw new Error("useAuth must be used within AuthProvider");
  return ctx;
}
