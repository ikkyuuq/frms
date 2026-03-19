/**
 * User domain types for the FRMS web dashboard.
 *
 * Users authenticate via Firebase and are assigned role-based access
 * levels that determine their permissions within the system.
 */

/** RBAC roles in ascending order of privilege. */
export type UserRole =
  | "user"
  | "responder"
  | "responder_admin"
  | "admin";

/**
 * A registered FRMS user account.
 *
 * Users may be civilians (`user`), field responders, authority-level
 * administrators, or system-wide administrators. Notification
 * preferences and geographic location are stored alongside the
 * profile for alert targeting.
 */
export interface User {
  /** Unique user identifier (UUID). */
  id: string;

  /** Firebase Authentication UID linked to this account. */
  firebase_uid: string;

  /** E-mail address on file. */
  email: string;

  /** Country dialling code (e.g. `"+63"`). */
  country_code?: string;

  /** Phone number in national format. */
  phone_number?: string;

  /** Public display name. */
  display_name: string;

  /** URL of the user's profile photo. */
  photo_url?: string;

  /** Authentication provider (e.g. `"google.com"`, `"password"`). */
  provider?: string;

  /** Whether the user's e-mail has been verified. */
  verified: boolean;

  /** Assigned RBAC role. */
  role: UserRole;

  /** Whether the account is active and can log in. */
  is_active: boolean;

  /** Last-reported latitude for proximity-based alerts. */
  latitude?: number;

  /** Last-reported longitude for proximity-based alerts. */
  longitude?: number;

  /** Radius (km) used to filter nearby alerts and emergencies. */
  notify_radius_km: number;

  /** Minimum alert severity to receive notifications for. */
  min_alert_severity: string;

  /** Whether push notifications are enabled. */
  push_enabled: boolean;

  /** Whether e-mail notifications are enabled. */
  email_enabled: boolean;

  /** Whether SMS notifications are enabled. */
  sms_enabled: boolean;

  /** ISO-8601 timestamp of the last successful login. */
  last_login_at?: string;

  /** ISO-8601 account creation timestamp. */
  created_at: string;

  /** ISO-8601 last-profile-update timestamp. */
  updated_at: string;
}

/**
 * Aggregated user settings shown on the settings page.
 *
 * This is a flattened, display-oriented view of user preferences
 * returned by the `/user/settings` endpoint.
 */
export interface UserSettings {
  /** The user's unique identifier. */
  user_id: string;

  /** Current display name. */
  display_name: string;

  /** Registered e-mail address. */
  email: string;

  /** Whether the e-mail has been verified. */
  email_verified: boolean;

  /** Notification channel toggles. */
  notifications: {
    push_enabled: boolean;
    email_enabled: boolean;
  };

  /** Minimum alert severity for which notifications are sent. */
  alert_severity: string;

  /** Geographic radius (km) for alert filtering. */
  notify_radius: number;
}

/**
 * Numeric privilege levels for each {@link UserRole}.
 *
 * Higher values represent greater access. Used by {@link hasRole}
 * for quick role-level comparisons.
 */
export const ROLE_LEVEL: Record<UserRole, number> = {
  user: 1,
  responder: 2,
  responder_admin: 3,
  admin: 4,
};

/**
 * Check whether a user meets a minimum role requirement.
 *
 * @param user - The user to check (may be `null` when unauthenticated).
 * @param minRole - The minimum role required.
 * @returns `true` if the user's role level is greater than or equal to
 *   the required level, or `false` if the user is `null` or lacks
 *   sufficient privileges.
 */
export function hasRole(user: User | null, minRole: UserRole): boolean {
  if (!user) return false;
  return ROLE_LEVEL[user.role] >= ROLE_LEVEL[minRole];
}
