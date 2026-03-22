import { apiFetch } from "@/config/api";
import type { Emergency, DashboardStats } from "@/types/emergency";

export const emergencyService = {
  list: () => apiFetch<Emergency[]>("/emergency"),

  get: (id: string) => apiFetch<Emergency>(`/emergency/${id}`),

  // Backend returns the caller's currently active emergency (if any), so this
  // remains a single-object fetch instead of a list endpoint.
  getMine: () => apiFetch<Emergency>("/emergency/mine"),

  trigger: (payload: {
    type: string;
    number_of_people: number;
    message?: string;
    location: { latitude: number; longitude: number };
  }) =>
    apiFetch<Emergency>("/emergency/trigger", {
      method: "POST",
      // Payload mirrors mobile/web trigger schema so shared validation applies.
      body: JSON.stringify(payload),
    }).catch(async (error) => {
      // On weak networks the request can timeout client-side after the backend
      // already accepted it. Reconcile by checking for an active emergency.
      try {
        const existing = await apiFetch<Emergency>("/emergency/mine");
        if (existing) {
          return existing;
        }
      } catch {
        // No active emergency found; rethrow original trigger failure below.
      }
      throw error;
    }),

  cancel: () => apiFetch<void>("/emergency/cancel", { method: "POST" }),

  // Accept on behalf of authority (admin only)
  acceptAsAuthority: (id: string, authority_id: string) =>
    apiFetch<Emergency>(`/emergency/${id}/accept`, {
      method: "POST",
      body: JSON.stringify({ authority_id }),
    }),

  // Assign team to already accepted emergency
  assignTeam: (id: string, team_id: string) =>
    apiFetch<Emergency>(`/emergency/${id}/assign`, {
      method: "POST",
      body: JSON.stringify({ team_id }),
    }),

  // Cancel authority acceptance and return to pending (admin only)
  cancelAcceptance: (id: string) =>
    apiFetch<Emergency>(`/emergency/${id}/cancel-acceptance`, {
      method: "POST",
    }),

  // Team lead accepts assignment (assigned -> dispatched)
  teamAccept: (id: string, team_id: string) =>
    apiFetch<void>(`/emergency/${id}/team-accept`, {
      method: "POST",
      body: JSON.stringify({ team_id }),
    }),

  // Team lead rejects assignment (stays assigned, clears team fields)
  teamReject: (id: string, team_id: string, reason: string) =>
    apiFetch<void>(`/emergency/${id}/team-reject`, {
      method: "POST",
      body: JSON.stringify({ team_id, reason }),
    }),

  updateStatus: (id: string, status: string) =>
    apiFetch<Emergency>(`/emergency/${id}/status`, {
      method: "POST",
      body: JSON.stringify({ status }),
    }),

  resolve: (id: string, notes?: string) =>
    apiFetch<Emergency>(`/emergency/${id}/resolve`, {
      method: "POST",
      // Send an object even without notes to keep JSON contract explicit.
      body: JSON.stringify(notes ? { notes } : {}),
    }),

  addNote: (id: string, note: string) =>
    apiFetch<void>(`/emergency/${id}/notes`, {
      method: "POST",
      body: JSON.stringify({ note }),
    }),

  dashboard: () => apiFetch<DashboardStats>("/emergency/dashboard"),
};
