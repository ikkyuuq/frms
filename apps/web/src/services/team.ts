import { apiFetch } from "@/config/api";
import type {
  Team,
  TeamMember,
  CreateTeamPayload,
  UpdateTeamPayload,
} from "@/types/team";

export const teamService = {
  list: () => apiFetch<Team[]>("/teams"),
  get: (id: string) => apiFetch<Team>(`/teams/${id}`),
  // Scope teams to the authenticated user (member/admin) for dashboard views.
  getMine: () => apiFetch<Team[]>("/teams/mine"),
  create: (payload: CreateTeamPayload) =>
    apiFetch<Team>("/teams", {
      method: "POST",
      body: JSON.stringify(payload),
    }),
  update: (id: string, payload: UpdateTeamPayload) =>
    apiFetch<Team>(`/teams/${id}`, {
      method: "PUT",
      body: JSON.stringify(payload),
    }),
  delete: (id: string) =>
    apiFetch<void>(`/teams/${id}`, { method: "DELETE" }),

  getMembers: (id: string) =>
    apiFetch<TeamMember[]>(`/teams/${id}/members`),
  addMember: (
    id: string,
    user_id: string,
    role?: string,
  ) =>
    apiFetch<TeamMember>(`/teams/${id}/members`, {
      method: "POST",
      // Default role keeps existing API contract for callers that only provide user_id.
      body: JSON.stringify({ user_id, role: role || "member" }),
    }),
  updateMemberRole: (teamId: string, userId: string, role: string) =>
    apiFetch<TeamMember>(`/teams/${teamId}/members/${userId}`, {
      method: "PUT",
      body: JSON.stringify({ role }),
    }),
  removeMember: (teamId: string, userId: string) =>
    apiFetch<void>(`/teams/${teamId}/members/${userId}`, {
      method: "DELETE",
    }),
};
