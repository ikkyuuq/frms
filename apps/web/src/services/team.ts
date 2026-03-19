/**
 * Team service for the FRMS web dashboard.
 *
 * Provides CRUD operations for response teams and their member
 * rosters. Includes endpoints scoped to the current user's teams.
 */

import { apiFetch } from "@/config/api";
import type {
  Team,
  TeamMember,
  CreateTeamPayload,
  UpdateTeamPayload,
} from "@/types/team";

export const teamService = {
  /**
   * List all teams in the system.
   *
   * @returns Array of {@link Team} objects.
   */
  list: () => apiFetch<Team[]>("/teams"),

  /**
   * Retrieve a single team by ID.
   *
   * @param id - Team UUID.
   * @returns The team record.
   */
  get: (id: string) => apiFetch<Team>(`/teams/${id}`),

  /**
   * List teams the current user belongs to.
   *
   * @returns Array of the user's {@link Team} memberships.
   */
  getMine: () => apiFetch<Team[]>("/teams/mine"),

  /**
   * Create a new response team.
   *
   * @param payload - Team fields.
   * @returns The newly created team.
   */
  create: (payload: CreateTeamPayload) =>
    apiFetch<Team>("/teams", {
      method: "POST",
      body: JSON.stringify(payload),
    }),

  /**
   * Update an existing team's details.
   *
   * @param id - Team UUID.
   * @param payload - Partial fields to update.
   * @returns The updated team.
   */
  update: (id: string, payload: UpdateTeamPayload) =>
    apiFetch<Team>(`/teams/${id}`, {
      method: "PUT",
      body: JSON.stringify(payload),
    }),

  /**
   * Delete a team.
   *
   * @param id - Team UUID.
   */
  delete: (id: string) =>
    apiFetch<void>(`/teams/${id}`, { method: "DELETE" }),

  // ──────────────────────────────────────────────
  // Member management
  // ──────────────────────────────────────────────

  /**
   * List all members of a team.
   *
   * @param id - Team UUID.
   * @returns Array of {@link TeamMember} objects with user profiles.
   */
  getMembers: (id: string) =>
    apiFetch<TeamMember[]>(`/teams/${id}/members`),

  /**
   * Add a user to a team.
   *
   * @param id - Team UUID.
   * @param user_id - User ID to add.
   * @param role - Role to assign (defaults to `"member"`).
   * @returns The newly created membership record.
   */
  addMember: (
    id: string,
    user_id: string,
    role?: string,
  ) =>
    apiFetch<TeamMember>(`/teams/${id}/members`, {
      method: "POST",
      body: JSON.stringify({ user_id, role: role || "member" }),
    }),

  /**
   * Update a team member's role.
   *
   * @param teamId - Team UUID.
   * @param userId - User ID of the member.
   * @param role - New role to assign.
   * @returns The updated membership record.
   */
  updateMemberRole: (teamId: string, userId: string, role: string) =>
    apiFetch<TeamMember>(`/teams/${teamId}/members/${userId}`, {
      method: "PUT",
      body: JSON.stringify({ role }),
    }),

  /**
   * Remove a member from a team.
   *
   * @param teamId - Team UUID.
   * @param userId - User ID of the member to remove.
   */
  removeMember: (teamId: string, userId: string) =>
    apiFetch<void>(`/teams/${teamId}/members/${userId}`, {
      method: "DELETE",
    }),
};
