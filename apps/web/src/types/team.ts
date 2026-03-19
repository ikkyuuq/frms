/**
 * Team and team-member types for the FRMS web dashboard.
 *
 * Teams are the operational units that respond to emergencies. Each
 * team belongs to an authority and is composed of members with
 * defined roles.
 */

import type { User } from "./user";

/** Role of a member within a team. */
export type TeamMemberRole = "member" | "lead";

/**
 * A response team operating under an {@link Authority}.
 *
 * Teams define their own geographic coverage area and contact
 * information for coordination during emergency dispatch.
 */
export interface Team {
  /** Unique team identifier (UUID). */
  id: string;

  /** Parent authority ID, if the team is affiliated with one. */
  authority_id?: string;

  /** Display name of the team. */
  name: string;

  /** Optional free-text description of the team's capabilities. */
  description?: string;

  /** Latitude of the team's base of operations. */
  center_latitude?: number;

  /** Longitude of the team's base of operations. */
  center_longitude?: number;

  /** Radius (km) within which the team can respond. */
  response_radius_km: number;

  /** Whether the team is currently available for dispatch. */
  is_active: boolean;

  /** Team contact e-mail. */
  contact_email?: string;

  /** Team contact phone number. */
  contact_phone?: string;

  /** Number of active members in the team. */
  member_count: number;

  /** ISO-8601 creation timestamp. */
  created_at: string;

  /** ISO-8601 last-update timestamp. */
  updated_at: string;
}

/** A user's membership record within a team. */
export interface TeamMember {
  /** Unique membership identifier (UUID). */
  id: string;

  /** The team this membership belongs to. */
  team_id: string;

  /** The user who is a member. */
  user_id: string;

  /** The member's role within the team. */
  role: TeamMemberRole;

  /** Whether the membership is currently active. */
  is_active: boolean;

  /** ISO-8601 timestamp when the user joined the team. */
  joined_at: string;

  /** The full user object, eagerly loaded for display. */
  user: User;
}

/** Request body for creating a new team. */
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

/** Partial request body for updating an existing team. */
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
