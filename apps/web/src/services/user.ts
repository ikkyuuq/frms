import { apiFetch } from "@/config/api";
import type { UserSettings, User } from "@/types/user";

export const userService = {
  getSettings: () => apiFetch<UserSettings>("/user/settings"),
  updateLocation: (latitude: number, longitude: number) =>
    apiFetch<void>("/user/location", {
      method: "PUT",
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
    sms_enabled: boolean;
  }) =>
    apiFetch<void>("/user/settings/notifications", {
      method: "PUT",
      body: JSON.stringify(channels),
    }),
  assignRole: (userId: string, role: string) =>
    apiFetch<User>(`/users/${userId}/role`, {
      method: "PUT",
      body: JSON.stringify({ role }),
    }),
};
