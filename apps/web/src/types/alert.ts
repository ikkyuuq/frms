export interface Alert {
  id: string;
  event: "flood" | "rain" | "emergency";
  severity: "info" | "danger" | "critical";
  source: string;
  status: "pending" | "active" | "resolved" | "dismissed";
  message: string;
  location?: { latitude: number; longitude: number };
  // Metadata carries event-specific fields (e.g. emergency/team IDs) for deep-link handling.
  metadata?: Record<string, unknown>;
  created_at: string;
  updated_at: string;
}
