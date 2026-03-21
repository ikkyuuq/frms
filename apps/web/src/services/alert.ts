import { apiFetch } from "@/config/api";
import type { Alert } from "@/types/alert";

export const alertService = {
  // Recent list backs compact alert widgets; detail endpoint serves drill-down pages.
  getRecent: () => apiFetch<Alert[]>("/alert/recent"),
  // Route stays singular for backward compatibility with existing API contracts.
  get: (id: string) => apiFetch<Alert>(`/alert/${id}`),
};
