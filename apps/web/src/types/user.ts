export type UserRole =
  | "user"
  | "member_authority"
  | "admin_authority"
  | "super_admin";

export interface User {
  id: string;
  firebase_uid: string;
  email: string;
  country_code?: string;
  phone_number?: string;
  display_name: string;
  photo_url?: string;
  device_token?: string;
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
  display_name: string;
  notifications: {
    push_enabled: boolean;
    email_enabled: boolean;
    sms_enabled: boolean;
  };
  alert_severity: string;
  notify_radius: number;
}

export const ROLE_LEVEL: Record<UserRole, number> = {
  user: 1,
  member_authority: 2,
  admin_authority: 3,
  super_admin: 4,
};

export function hasRole(user: User | null, minRole: UserRole): boolean {
  if (!user) return false;
  return ROLE_LEVEL[user.role] >= ROLE_LEVEL[minRole];
}
