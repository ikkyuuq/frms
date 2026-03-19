/**
 * User service for the FRMS web dashboard.
 *
 * Provides endpoints for managing the current user's profile settings,
 * notification preferences, and geographic location. Also includes
 * admin-level role assignment.
 */

import { apiFetch } from "@/config/api";
import type { UserSettings, User } from "@/types/user";

export const userService = {
  /**
   * Retrieve the current user's aggregated settings.
   *
   * Returns a flattened view of profile, notification, and alert
   * preferences suitable for the settings page.
   *
   * @returns The user's settings.
   */
  getSettings: () => apiFetch<UserSettings>("/user/settings"),

  /**
   * Update the current user's geographic location.
   *
   * Used for proximity-based alert targeting.
   *
   * @param latitude - New latitude.
   * @param longitude - New longitude.
   */
  updateLocation: (latitude: number, longitude: number) =>
    apiFetch<void>("/user/location", {
      method: "PUT",
      body: JSON.stringify({ latitude, longitude }),
    }),

  /**
   * Update the notification radius for alert filtering.
   *
   * @param notify_radius - New radius in kilometres.
   */
  updateNotifyRadius: (notify_radius: number) =>
    apiFetch<void>("/user/settings/notify-radius", {
      method: "PUT",
      body: JSON.stringify({ notify_radius }),
    }),

  /**
   * Toggle notification channels on or off.
   *
   * @param channels - Push and e-mail enable flags.
   */
  updateNotifications: (channels: {
    push_enabled: boolean;
    email_enabled: boolean;
  }) =>
    apiFetch<void>("/user/settings/notifications", {
      method: "PUT",
      body: JSON.stringify(channels),
    }),

  /**
   * Assign a role to a user (admin only).
   *
   * @param userId - Target user's ID.
   * @param role - Role to assign (e.g. `"responder"`, `"admin"`).
   * @returns The updated user record.
   */
  assignRole: (userId: string, role: string) =>
    apiFetch<User>(`/users/${userId}/role`, {
      method: "PUT",
      body: JSON.stringify({ role }),
    }),
};
