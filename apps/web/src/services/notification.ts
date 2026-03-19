/**
 * Notification service for the FRMS web dashboard.
 *
 * Provides access to the current user's notification inbox including
 * listing, reading, and marking notifications as read.
 */

import { apiFetch } from "@/config/api";
import type { Notification, UnreadCount } from "@/types/notification";

export const notificationService = {
  /**
   * List all notifications for the current user.
   *
   * @returns Array of {@link Notification} objects with embedded alerts.
   */
  list: () => apiFetch<Notification[]>("/notifications"),

  /**
   * Retrieve a single notification by ID.
   *
   * @param id - Notification UUID.
   * @returns The notification with its embedded alert.
   */
  get: (id: string) => apiFetch<Notification>(`/notifications/${id}`),

  /**
   * Get the count of unread notifications for the current user.
   *
   * Useful for rendering a badge in the navigation bar.
   *
   * @returns Object containing the unread count.
   */
  getUnreadCount: () =>
    apiFetch<UnreadCount>("/notifications/unread-count"),

  /**
   * Mark all notifications as read for the current user.
   */
  markAllRead: () =>
    apiFetch<void>("/notifications/mark-all-read", { method: "PUT" }),

  /**
   * Mark a single notification as read.
   *
   * @param id - Notification UUID.
   */
  markRead: (id: string) =>
    apiFetch<void>(`/notifications/${id}/read`, { method: "PUT" }),
};
