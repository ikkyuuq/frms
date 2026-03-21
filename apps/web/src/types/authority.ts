import type { User } from "./user";

export interface Authority {
  id: string;
  name: string;
  description?: string;
  admin_user_id?: string;
  center_latitude?: number;
  center_longitude?: number;
  response_radius_km: number;
  contact_email?: string;
  contact_phone?: string;
  is_active: boolean;
  team_count?: number;
  created_at: string;
  updated_at: string;
}

export interface AuthorityWithAdmin extends Authority {
  // Present only on enriched admin endpoints to avoid over-fetching user payloads.
  admin?: User;
}

export interface CreateAuthorityPayload {
  name: string;
  description?: string;
  admin_user_id?: string;
  center_latitude?: number;
  center_longitude?: number;
  response_radius_km?: number;
  contact_email?: string;
  contact_phone?: string;
}

export interface UpdateAuthorityPayload {
  name?: string;
  description?: string;
  admin_user_id?: string;
  center_latitude?: number;
  center_longitude?: number;
  response_radius_km?: number;
  contact_email?: string;
  contact_phone?: string;
  is_active?: boolean;
}
