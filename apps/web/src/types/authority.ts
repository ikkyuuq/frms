/**
 * Authority domain types for the FRMS web dashboard.
 *
 * An Authority represents a disaster-response organisation (e.g. local
 * fire department, municipal DRRM office) that owns teams and manages
 * emergency responses within a geographic area.
 */

import type { User } from "./user";

/**
 * A disaster-response authority with its geographic coverage area.
 *
 * Each authority is optionally governed by an admin user and owns the
 * response teams that handle emergencies within its `response_radius_km`.
 */
export interface Authority {
  /** Unique authority identifier (UUID). */
  id: string;

  /** Official name of the authority. */
  name: string;

  /** Optional free-text description. */
  description?: string;

  /** User ID of the authority administrator, if assigned. */
  admin_user_id?: string;

  /** Latitude of the authority's centre of operations. */
  center_latitude?: number;

  /** Longitude of the authority's centre of operations. */
  center_longitude?: number;

  /** Radius (km) around the centre within which the authority responds. */
  response_radius_km: number;

  /** Public contact e-mail address. */
  contact_email?: string;

  /** Public contact phone number. */
  contact_phone?: string;

  /** Whether the authority is currently operational. */
  is_active: boolean;

  /** Number of teams under this authority (populated by some endpoints). */
  team_count?: number;

  /** ISO-8601 creation timestamp. */
  created_at: string;

  /** ISO-8601 last-update timestamp. */
  updated_at: string;
}

/** Authority with its administrator {@link User} eagerly loaded. */
export interface AuthorityWithAdmin extends Authority {
  /** The admin user object, if an admin has been assigned. */
  admin?: User;
}

/** Request body for creating a new authority. */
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

/** Partial request body for updating an existing authority. */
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
