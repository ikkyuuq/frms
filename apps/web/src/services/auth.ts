/**
 * Authentication service for the FRMS web dashboard.
 *
 * Handles the Firebase-to-backend auth exchange and session
 * introspection. The client authenticates with Firebase first, then
 * sends the resulting ID token to the backend which issues its own
 * session.
 */

import { apiFetch } from "@/config/api";
import type { User } from "@/types/user";

export const authService = {
  /**
   * Exchange a Firebase ID token for an FRMS backend session.
   *
   * The backend verifies the token with Firebase Admin SDK, creates
   * or updates the user record, and returns the full {@link User}
   * profile.
   *
   * @param id_token - A Firebase Auth ID token obtained on the client.
   * @returns The authenticated user profile.
   */
  loginWithFirebase: (id_token: string) =>
    apiFetch<User>("/auth/firebase", {
      method: "POST",
      body: JSON.stringify({ id_token }),
    }),

  /**
   * Fetch the currently authenticated user's profile.
   *
   * Uses the stored bearer token to resolve the session. Useful for
   * rehydrating auth state on page load.
   *
   * @returns The current user's profile.
   */
  getMe: () => apiFetch<User>("/auth/me"),
};
