/**
 * Authority service for the FRMS web dashboard.
 *
 * Provides CRUD operations for disaster-response authorities and
 * admin-level assignment endpoints. Includes responder-admin scoped
 * endpoints for managing the current user's authority.
 */

import { apiFetch } from "@/config/api";
import type { Authority, AuthorityWithAdmin, CreateAuthorityPayload, UpdateAuthorityPayload } from "@/types/authority";

export const authorityService = {
  // ──────────────────────────────────────────────
  // Admin endpoints (system-wide authority management)
  // ──────────────────────────────────────────────

  /**
   * List all authorities in the system.
   *
   * @returns Array of {@link Authority} objects.
   */
  list: () => apiFetch<Authority[]>("/authorities"),

  /**
   * Retrieve a single authority with its admin user eagerly loaded.
   *
   * @param id - Authority UUID.
   * @returns The authority with its admin profile, if assigned.
   */
  get: (id: string) => apiFetch<AuthorityWithAdmin>(`/authorities/${id}`),

  /**
   * Create a new authority.
   *
   * @param payload - Authority fields.
   * @returns The newly created authority.
   */
  create: (payload: CreateAuthorityPayload) =>
    apiFetch<Authority>("/authorities", {
      method: "POST",
      body: JSON.stringify(payload),
    }),

  /**
   * Update an existing authority.
   *
   * @param id - Authority UUID.
   * @param payload - Partial fields to update.
   * @returns The updated authority.
   */
  update: (id: string, payload: UpdateAuthorityPayload) =>
    apiFetch<Authority>(`/authorities/${id}`, {
      method: "PUT",
      body: JSON.stringify(payload),
    }),

  /**
   * Delete an authority.
   *
   * @param id - Authority UUID.
   */
  delete: (id: string) =>
    apiFetch<void>(`/authorities/${id}`, {
      method: "DELETE",
    }),

  /**
   * Assign an administrator to an authority.
   *
   * @param id - Authority UUID.
   * @param adminUserId - User ID to designate as authority admin.
   */
  assignAdmin: (id: string, adminUserId: string) =>
    apiFetch<void>(`/authorities/${id}/assign-admin`, {
      method: "POST",
      body: JSON.stringify({ admin_user_id: adminUserId }),
    }),

  /**
   * Remove the administrator from an authority.
   *
   * @param id - Authority UUID.
   */
  removeAdmin: (id: string) =>
    apiFetch<void>(`/authorities/${id}/admin`, {
      method: "DELETE",
    }),

  // ──────────────────────────────────────────────
  // Responder Admin endpoints (scoped to current user)
  // ──────────────────────────────────────────────

  /**
   * Retrieve the primary authority managed by the current responder_admin.
   *
   * @returns The admin's authority with admin profile populated.
   */
  getMine: () => apiFetch<AuthorityWithAdmin>("/authorities/mine"),

  /**
   * Retrieve all authorities managed by the current responder_admin.
   *
   * @returns Array of authorities (useful for users managing multiple regions).
   */
  getMineAll: () => apiFetch<AuthorityWithAdmin[]>("/authorities/mine-all"),
};
