import type { User } from "./user";

export type TeamMemberRole = "member" | "lead";

export interface Team {
  id: string;
  authority_id?: string;
  name: string;
  description?: string;
  center_latitude?: number;
  center_longitude?: number;
  response_radius_km: number;
  is_active: boolean;
  contact_email?: string;
  contact_phone?: string;
  member_count: number;
  created_at: string;
  updated_at: string;
}

export interface TeamMember {
  id: string;
  team_id: string;
  user_id: string;
  role: TeamMemberRole;
  is_active: boolean;
  joined_at: string;
  // Embedded user snapshot avoids extra joins/fetches in member management pages.
  user: User;
}

export interface CreateTeamPayload {
  authority_id?: string;
  name: string;
  description?: string;
  center_latitude?: number;
  center_longitude?: number;
  response_radius_km?: number;
  contact_email?: string;
  contact_phone?: string;
}

export interface UpdateTeamPayload {
  authority_id?: string;
  name?: string;
  description?: string;
  center_latitude?: number;
  center_longitude?: number;
  response_radius_km?: number;
  contact_email?: string;
  contact_phone?: string;
  is_active?: boolean;
}
