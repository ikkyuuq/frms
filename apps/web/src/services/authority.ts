import { apiFetch } from "@/config/api";
import type { Authority, AuthorityWithAdmin, CreateAuthorityPayload, UpdateAuthorityPayload } from "@/types/authority";

export const authorityService = {
  // Admin endpoints
  list: () => apiFetch<Authority[]>("/authorities"),

  get: (id: string) => apiFetch<AuthorityWithAdmin>(`/authorities/${id}`),

  create: (payload: CreateAuthorityPayload) =>
    apiFetch<Authority>("/authorities", {
      method: "POST",
      body: JSON.stringify(payload),
    }),

  update: (id: string, payload: UpdateAuthorityPayload) =>
    apiFetch<Authority>(`/authorities/${id}`, {
      method: "PUT",
      body: JSON.stringify(payload),
    }),

  delete: (id: string) =>
    apiFetch<void>(`/authorities/${id}`, {
      method: "DELETE",
    }),

  assignAdmin: (id: string, adminUserId: string) =>
    apiFetch<void>(`/authorities/${id}/assign-admin`, {
      method: "POST",
      // Contract uses admin_user_id to match backend DTO and audit logs.
      body: JSON.stringify({ admin_user_id: adminUserId }),
    }),

  removeAdmin: (id: string) =>
    apiFetch<void>(`/authorities/${id}/admin`, {
      method: "DELETE",
    }),

  // Responder Admin endpoints
  getMine: () => apiFetch<AuthorityWithAdmin>("/authorities/mine"),
  // Multi-authority support endpoint for users who administer more than one authority.
  getMineAll: () => apiFetch<AuthorityWithAdmin[]>("/authorities/mine-all"),
};
