import { apiFetch } from "@/config/api";
import type { UserSettings, User } from "@/types/user";

export const userService = {
  // Returns backend-normalized settings, including defaults for missing fields.
  getSettings: () => apiFetch<UserSettings>("/user/settings"),
  updateLocation: (latitude: number, longitude: number) =>
    apiFetch<void>("/user/location", {
      method: "PUT",
      // Server expects canonical numeric fields to keep geospatial updates idempotent.
      body: JSON.stringify({ latitude, longitude }),
    }),
  updateNotifyRadius: (notify_radius: number) =>
    apiFetch<void>("/user/settings/notify-radius", {
      method: "PUT",
      body: JSON.stringify({ notify_radius }),
    }),
  updateNotifications: (channels: {
    push_enabled: boolean;
    email_enabled: boolean;
  }) =>
    apiFetch<void>("/user/settings/notifications", {
      method: "PUT",
      // Send full channel object to keep updates idempotent across retries.
      body: JSON.stringify(channels),
    }),
  assignRole: (userId: string, role: string) =>
    apiFetch<User>(`/users/${userId}/role`, {
      method: "PUT",
      body: JSON.stringify({ role }),
    }),
};
