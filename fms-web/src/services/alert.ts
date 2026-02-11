import { apiFetch } from "@/config/api";
import type { Alert } from "@/types/alert";

export const alertService = {
  getRecent: () => apiFetch<Alert[]>("/alert/recent"),
  get: (id: string) => apiFetch<Alert>(`/alert/${id}`),
};
