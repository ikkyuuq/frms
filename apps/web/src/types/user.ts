export type UserRole =
  | "user"
  | "responder"
  | "responder_admin"
  | "admin";

export interface User {
  id: string;
  firebase_uid: string;
  email: string;
  country_code?: string;
  phone_number?: string;
  display_name: string;
  photo_url?: string;
  provider?: string;
  verified: boolean;
  role: UserRole;
  is_active: boolean;
  latitude?: number;
  longitude?: number;
  notify_radius_km: number;
  min_alert_severity: string;
  push_enabled: boolean;
  email_enabled: boolean;
  sms_enabled: boolean;
  last_login_at?: string;
  created_at: string;
  updated_at: string;
}

export interface UserSettings {
  user_id: string;
  display_name: string;
  email: string;
  email_verified: boolean;
  notifications: {
    push_enabled: boolean;
    email_enabled: boolean;
  };
  alert_severity: string;
  notify_radius: number;
}

export const ROLE_LEVEL: Record<UserRole, number> = {
  user: 1,
  responder: 2,
  responder_admin: 3,
  admin: 4,
};

export function hasRole(user: User | null, minRole: UserRole): boolean {
  if (!user) return false;
  // Numeric comparison keeps authorization checks consistent across route guards,
  // menu rendering, and action-level permission gates.
  return ROLE_LEVEL[user.role] >= ROLE_LEVEL[minRole];
}
