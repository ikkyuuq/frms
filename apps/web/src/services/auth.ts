import { apiFetch } from "@/config/api";
import type { User } from "@/types/user";

export const authService = {
  loginWithFirebase: (id_token: string) =>
    apiFetch<User>("/auth/firebase", {
      method: "POST",
      body: JSON.stringify({ id_token }),
    }),

  getMe: () => apiFetch<User>("/auth/me"),
};
