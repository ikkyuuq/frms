/**
 * @file Firebase initialisation and shared service instances.
 *
 * Initialises the Firebase app from Vite environment variables and exports
 * ready-to-use handles for Auth, Realtime Database, Cloud Messaging, and
 * social OAuth providers.
 */

import { initializeApp } from "firebase/app";
import { getAuth, GoogleAuthProvider, FacebookAuthProvider } from "firebase/auth";
import { getDatabase } from "firebase/database";
import { getMessaging, getToken, onMessage, deleteToken, type Messaging } from "firebase/messaging";

/** Firebase project configuration sourced from Vite `VITE_FIREBASE_*` env vars. */
const firebaseConfig = {
  apiKey: import.meta.env.VITE_FIREBASE_API_KEY,
  authDomain: import.meta.env.VITE_FIREBASE_AUTH_DOMAIN,
  projectId: import.meta.env.VITE_FIREBASE_PROJECT_ID,
  storageBucket: import.meta.env.VITE_FIREBASE_STORAGE_BUCKET,
  messagingSenderId: import.meta.env.VITE_FIREBASE_MESSAGING_SENDER_ID,
  appId: import.meta.env.VITE_FIREBASE_APP_ID,
  measurementId: import.meta.env.VITE_FIREBASE_MEASUREMENT_ID,
  databaseURL: import.meta.env.VITE_FIREBASE_DATABASE_URL,
};

/** Initialised Firebase application instance. */
export const app = initializeApp(firebaseConfig);

/** Firebase Authentication instance. */
export const auth = getAuth(app);

/** Firebase Realtime Database instance. */
export const db = getDatabase(app);

/** OAuth provider for Google sign-in via popup. */
export const googleProvider = new GoogleAuthProvider();

/** OAuth provider for Facebook sign-in (includes `email` scope). */
export const facebookProvider = new FacebookAuthProvider();
facebookProvider.addScope("email");

/**
 * Firebase Cloud Messaging instance, or `null` when the browser does not
 * support the Push API / Notifications API.
 */
let messaging: Messaging | null = null;
try {
  messaging = getMessaging(app);
} catch {
  console.warn("FCM not supported in this browser");
}

export { messaging, getToken, onMessage, deleteToken };
