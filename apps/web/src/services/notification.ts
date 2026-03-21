import { apiFetch } from "@/config/api";
import type { Notification, UnreadCount } from "@/types/notification";

export const notificationService = {
  // Returns alert-enriched rows used directly by notifications timeline UI.
  list: () => apiFetch<Notification[]>("/notifications"),
  get: (id: string) => apiFetch<Notification>(`/notifications/${id}`),
  getUnreadCount: () =>
    apiFetch<UnreadCount>("/notifications/unread-count"),
  // Mark-all is idempotent and safe to call repeatedly from multiple tabs.
  markAllRead: () =>
    apiFetch<void>("/notifications/mark-all-read", { method: "PUT" }),
  markRead: (id: string) =>
    apiFetch<void>(`/notifications/${id}/read`, { method: "PUT" }),
};
