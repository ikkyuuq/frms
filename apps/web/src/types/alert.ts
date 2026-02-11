export interface Alert {
  id: string;
  event: "flood" | "rain" | "emergency";
  severity: "info" | "warning" | "danger" | "critical";
  source: string;
  status: "pending" | "active" | "resolved" | "dismissed";
  message: string;
  location?: { latitude: number; longitude: number };
  metadata?: Record<string, unknown>;
  created_at: string;
  updated_at: string;
}
