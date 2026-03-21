export type EmergencyStatus =
  // Ordered to mirror backend workflow progression and timeline rendering.
  | "pending"
  | "accepted"
  | "assigned"
  | "dispatched"
  | "resolved"
  | "expired"
  | "cancelled";

export type EmergencyType =
  | "active_flood"
  | "normal_trapped"
  | "medical_support"
  | "evacuation"
  | "others";

export type EmergencyPriority = "low" | "medium" | "high" | "critical";

export type TeamAssignmentStatus = "pending" | "accepted" | "rejected";

export interface EmergencyLocation {
  latitude: number;
  longitude: number;
}

export interface EmergencyEvent {
  id: string;
  emergency_id: string;
  actor_id?: string;
  event_type: string;
  old_status?: string;
  new_status?: string;
  metadata?: Record<string, unknown>;
  created_at: string;
}

export interface TeamAssignment {
  id: string;
  emergency_id: string;
  team_id: string;
  team_name?: string;
  status: TeamAssignmentStatus;
  // Audit fields are optional because older records/events may predate
  // assignment-level actor tracking.
  assigned_by?: string;
  assigned_at: string;
  accepted_by?: string;
  accepted_at?: string;
  rejected_at?: string;
  rejection_reason?: string;
}

export interface Emergency {
  id: string;
  requester_id: string;
  requester_name?: string;
  requester_phone?: string;
  requester_country_code?: string;
  alert_id?: string;
  type: EmergencyType;
  priority: EmergencyPriority;
  number_of_people: number;
  message?: string;
  location: EmergencyLocation;
  status: EmergencyStatus;

  // Authority assignment
  authority_id?: string;
  authority_name?: string;

  // Acceptance
  accepted_by_user?: string;
  accepted_at?: string;

  // Assignment tracking
  assigned_by_user?: string;
  assigned_at?: string;

  // Multi-team assignments
  team_assignments?: TeamAssignment[];

  // Dispatch and resolution
  dispatched_at?: string;
  resolved_at?: string;
  resolution_notes?: string;

  // Timestamps
  created_at: string;
  updated_at: string;
  expires_at: string;

  // Event log
  events?: EmergencyEvent[];
}

export interface DashboardStats {
  pending: number;
  accepted: number;
  assigned: number;
  dispatched: number;
  resolved_today: number;
  expired_today: number;
  as_of: string;
}

export const EMERGENCY_TYPE_LABELS: Record<EmergencyType, string> = {
  active_flood: "Active Flood",
  normal_trapped: "Trapped / Stranded",
  medical_support: "Medical Emergency",
  evacuation: "Evacuation",
  others: "Other Emergency",
};

export const STATUS_LABELS: Record<EmergencyStatus, string> = {
  pending: "Pending",
  accepted: "Accepted",
  assigned: "Assigned",
  dispatched: "Dispatched",
  resolved: "Resolved",
  expired: "Expired",
  cancelled: "Cancelled",
};

/** Statuses that represent a terminal (final) state */
export const TERMINAL_STATUSES: EmergencyStatus[] = [
  "resolved",
  "expired",
  "cancelled",
];

/** Statuses that represent active response */
export const ACTIVE_STATUSES: EmergencyStatus[] = [
  // `pending` is excluded intentionally: incident exists but no authority has
  // committed to active response yet.
  "accepted",
  "assigned",
  "dispatched",
];
