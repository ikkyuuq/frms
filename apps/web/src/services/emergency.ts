/**
 * Emergency service for the FRMS web dashboard.
 *
 * Manages the full emergency lifecycle: triggering, authority
 * acceptance, team assignment, dispatch, and resolution. Also
 * provides the dashboard statistics endpoint for real-time overview
 * cards.
 */

import { apiFetch } from "@/config/api";
import type { Emergency, DashboardStats } from "@/types/emergency";

export const emergencyService = {
  /**
   * List all emergencies visible to the current user.
   *
   * @returns Array of {@link Emergency} objects.
   */
  list: () => apiFetch<Emergency[]>("/emergency"),

  /**
   * Retrieve a single emergency with its full event log.
   *
   * @param id - Emergency UUID.
   * @returns The emergency record with events.
   */
  get: (id: string) => apiFetch<Emergency>(`/emergency/${id}`),

  /**
   * Retrieve the current user's own emergency request (if any).
   *
   * @returns The user's active emergency, or the most recent one.
   */
  getMine: () => apiFetch<Emergency>("/emergency/mine"),

  /**
   * Trigger a new emergency request.
   *
   * Creates a `pending` emergency that authorities can accept.
   *
   * @param payload - Emergency details including type, location, and
   *   number of people affected.
   * @returns The newly created emergency.
   */
  trigger: (payload: {
    type: string;
    number_of_people: number;
    message?: string;
    location: { latitude: number; longitude: number };
  }) =>
    apiFetch<Emergency>("/emergency/trigger", {
      method: "POST",
      body: JSON.stringify(payload),
    }),

  /**
   * Cancel the current user's active emergency.
   *
   * Transitions the emergency to the `cancelled` terminal state.
   */
  cancel: () => apiFetch<void>("/emergency/cancel", { method: "POST" }),

  /**
   * Accept an emergency on behalf of an authority (admin only).
   *
   * Transitions the emergency from `pending` to `accepted`.
   *
   * @param id - Emergency UUID.
   * @param authority_id - The accepting authority's ID.
   * @returns The updated emergency.
   */
  acceptAsAuthority: (id: string, authority_id: string) =>
    apiFetch<Emergency>(`/emergency/${id}/accept`, {
      method: "POST",
      body: JSON.stringify({ authority_id }),
    }),

  /**
   * Assign a response team to an accepted emergency.
   *
   * Transitions the emergency from `accepted` to `assigned`.
   *
   * @param id - Emergency UUID.
   * @param team_id - The team to assign.
   * @returns The updated emergency.
   */
  assignTeam: (id: string, team_id: string) =>
    apiFetch<Emergency>(`/emergency/${id}/assign`, {
      method: "POST",
      body: JSON.stringify({ team_id }),
    }),

  /**
   * Cancel a prior authority acceptance, returning the emergency to
   * `pending` so other authorities can pick it up (admin only).
   *
   * @param id - Emergency UUID.
   */
  cancelAcceptance: (id: string) =>
    apiFetch<Emergency>(`/emergency/${id}/cancel-acceptance`, {
      method: "POST",
    }),

  /**
   * Team lead accepts a team assignment (transitions to `dispatched`).
   *
   * @param id - Emergency UUID.
   * @param team_id - The accepting team's ID.
   */
  teamAccept: (id: string, team_id: string) =>
    apiFetch<void>(`/emergency/${id}/team-accept`, {
      method: "POST",
      body: JSON.stringify({ team_id }),
    }),

  /**
   * Team lead rejects a team assignment.
   *
   * The emergency remains in `assigned` status and the team fields
   * are cleared so another team can be assigned.
   *
   * @param id - Emergency UUID.
   * @param team_id - The rejecting team's ID.
   * @param reason - Free-text rejection reason.
   */
  teamReject: (id: string, team_id: string, reason: string) =>
    apiFetch<void>(`/emergency/${id}/team-reject`, {
      method: "POST",
      body: JSON.stringify({ team_id, reason }),
    }),

  /**
   * Manually update an emergency's status.
   *
   * @param id - Emergency UUID.
   * @param status - Target status value.
   * @returns The updated emergency.
   */
  updateStatus: (id: string, status: string) =>
    apiFetch<Emergency>(`/emergency/${id}/status`, {
      method: "POST",
      body: JSON.stringify({ status }),
    }),

  /**
   * Resolve an emergency, marking it as handled.
   *
   * @param id - Emergency UUID.
   * @param notes - Optional resolution notes.
   * @returns The resolved emergency.
   */
  resolve: (id: string, notes?: string) =>
    apiFetch<Emergency>(`/emergency/${id}/resolve`, {
      method: "POST",
      body: JSON.stringify(notes ? { notes } : {}),
    }),

  /**
   * Append a free-text note to an emergency's event log.
   *
   * @param id - Emergency UUID.
   * @param note - The note content.
   */
  addNote: (id: string, note: string) =>
    apiFetch<void>(`/emergency/${id}/notes`, {
      method: "POST",
      body: JSON.stringify({ note }),
    }),

  /**
   * Fetch real-time emergency statistics for the dashboard overview.
   *
   * @returns A snapshot of emergency counts by status.
   */
  dashboard: () => apiFetch<DashboardStats>("/emergency/dashboard"),
};
