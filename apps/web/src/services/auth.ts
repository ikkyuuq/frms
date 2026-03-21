import { apiFetch } from "@/config/api";
import type { User } from "@/types/user";

export const authService = {
  loginWithFirebase: (id_token: string) =>
    apiFetch<User>("/auth/firebase", {
      method: "POST",
      // Backend exchanges Firebase identity for app-specific role/profile context.
      body: JSON.stringify({ id_token }),
    }),

  // Source of truth for current backend role/permissions after token exchange.
  getMe: () => apiFetch<User>("/auth/me"),
};
