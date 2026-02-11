import { apiFetch } from "@/config/api";
import type { Notification, UnreadCount } from "@/types/notification";

export const notificationService = {
  list: () => apiFetch<Notification[]>("/notifications"),
  get: (id: string) => apiFetch<Notification>(`/notifications/${id}`),
  getUnreadCount: () =>
    apiFetch<UnreadCount>("/notifications/unread-count"),
  markAllRead: () =>
    apiFetch<void>("/notifications/mark-all-read", { method: "PUT" }),
  markRead: (id: string) =>
    apiFetch<void>(`/notifications/${id}/read`, { method: "PUT" }),
};
