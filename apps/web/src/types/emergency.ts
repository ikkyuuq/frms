/**
 * Emergency domain types for the FRMS web dashboard.
 *
 * Emergencies represent real-world incidents reported by end users or
 * triggered automatically by high-severity alerts. They move through
 * a defined lifecycle from `pending` to one of the terminal states
 * (`resolved`, `expired`, or `cancelled`).
 */

/** All possible lifecycle statuses of an emergency. */
export type EmergencyStatus =
  | "pending"
  | "accepted"
  | "assigned"
  | "dispatched"
  | "resolved"
  | "expired"
  | "cancelled";

/** Categories of emergency incidents a user can report. */
export type EmergencyType =
  | "active_flood"
  | "normal_trapped"
  | "medical_support"
  | "evacuation"
  | "others";

/** Priority level that influences response urgency and UI ordering. */
export type EmergencyPriority = "low" | "medium" | "high" | "critical";

/** Status of a team's response to an assignment. */
export type TeamAssignmentStatus = "pending" | "accepted" | "rejected";

/** GPS coordinates of the emergency incident. */
export interface EmergencyLocation {
  latitude: number;
  longitude: number;
}

/**
 * An immutable audit-log entry recording a state change or action
 * taken on an emergency.
 */
export interface EmergencyEvent {
  /** Unique event identifier (UUID). */
  id: string;

  /** The emergency this event belongs to. */
  emergency_id: string;

  /** User ID of the person or system that triggered the event. */
  actor_id?: string;

  /** Short event type key (e.g. `"status_change"`, `"note_added"`). */
  event_type: string;

  /** Previous status before the change, if applicable. */
  old_status?: string;

  /** New status after the change, if applicable. */
  new_status?: string;

  /** Arbitrary context data associated with the event. */
  metadata?: Record<string, unknown>;

  /** ISO-8601 timestamp when the event was recorded. */
  created_at: string;
}

/**
 * A single team assignment within an emergency.
 *
 * An emergency can be assigned to multiple teams. Each assignment
 * tracks its own acceptance/rejection lifecycle independently.
 */
export interface TeamAssignment {
  /** Unique assignment identifier (UUID). */
  id: string;

  /** The emergency this assignment belongs to. */
  emergency_id: string;

  /** The team that was assigned. */
  team_id: string;

  /** Team name (populated by the backend for display). */
  team_name?: string;

  /** Whether the team has accepted or rejected the assignment. */
  status: TeamAssignmentStatus;

  /** User ID of the authority admin who made the assignment. */
  assigned_by?: string;

  /** ISO-8601 timestamp of the assignment. */
  assigned_at: string;

  /** User ID of the team lead who accepted, if any. */
  accepted_by?: string;

  /** ISO-8601 timestamp when the team accepted. */
  accepted_at?: string;

  /** ISO-8601 timestamp when the team rejected. */
  rejected_at?: string;

  /** Free-text reason provided on rejection. */
  rejection_reason?: string;
}

/**
 * Core emergency record representing a reported or system-triggered
 * incident requiring response.
 */
export interface Emergency {
  /** Unique emergency identifier (UUID). */
  id: string;

  /** User ID of the person who reported the emergency. */
  requester_id: string;

  /** Display name of the requester (populated for dashboard views). */
  requester_name?: string;

  /** Phone number of the requester. */
  requester_phone?: string;

  /** Country dialling code of the requester. */
  requester_country_code?: string;

  /** ID of the alert that triggered this emergency, if auto-generated. */
  alert_id?: string;

  /** Category of the emergency incident. */
  type: EmergencyType;

  /** Assessed priority level. */
  priority: EmergencyPriority;

  /** Number of people affected or requiring assistance. */
  number_of_people: number;

  /** Free-text description from the requester. */
  message?: string;

  /** GPS location of the incident. */
  location: EmergencyLocation;

  /** Current lifecycle status. */
  status: EmergencyStatus;

  // --- Authority assignment ---
  /** ID of the authority that accepted responsibility. */
  authority_id?: string;
  /** Name of the authority (populated for display). */
  authority_name?: string;

  // --- Acceptance ---
  /** User ID of the authority admin who accepted the emergency. */
  accepted_by_user?: string;
  /** ISO-8601 timestamp of acceptance. */
  accepted_at?: string;

  // --- Assignment tracking ---
  /** User ID of the person who assigned a team. */
  assigned_by_user?: string;
  /** ISO-8601 timestamp of team assignment. */
  assigned_at?: string;

  // --- Multi-team assignments ---
  /** Teams assigned to handle this emergency. */
  team_assignments?: TeamAssignment[];

  // --- Dispatch and resolution ---
  /** ISO-8601 timestamp when a team was dispatched. */
  dispatched_at?: string;
  /** ISO-8601 timestamp when the emergency was resolved. */
  resolved_at?: string;
  /** Free-text notes recorded at resolution. */
  resolution_notes?: string;

  // --- Timestamps ---
  /** ISO-8601 creation timestamp. */
  created_at: string;
  /** ISO-8601 last-update timestamp. */
  updated_at: string;
  /** ISO-8601 timestamp after which the emergency auto-expires. */
  expires_at: string;

  // --- Event log ---
  /** Chronological audit trail of state changes and actions. */
  events?: EmergencyEvent[];
}

/** Snapshot of emergency counts by status for the dashboard overview. */
export interface DashboardStats {
  /** Emergencies waiting for authority acceptance. */
  pending: number;
  /** Emergencies accepted by an authority. */
  accepted: number;
  /** Emergencies with a team assigned. */
  assigned: number;
  /** Emergencies with a team en-route. */
  dispatched: number;
  /** Emergencies resolved today. */
  resolved_today: number;
  /** Emergencies that expired today. */
  expired_today: number;
  /** ISO-8601 timestamp when these counts were computed. */
  as_of: string;
}

/** Human-readable labels for each {@link EmergencyType}. */
export const EMERGENCY_TYPE_LABELS: Record<EmergencyType, string> = {
  active_flood: "Active Flood",
  normal_trapped: "Trapped / Stranded",
  medical_support: "Medical Emergency",
  evacuation: "Evacuation",
  others: "Other Emergency",
};

/** Human-readable labels for each {@link EmergencyStatus}. */
export const STATUS_LABELS: Record<EmergencyStatus, string> = {
  pending: "Pending",
  accepted: "Accepted",
  assigned: "Assigned",
  dispatched: "Dispatched",
  resolved: "Resolved",
  expired: "Expired",
  cancelled: "Cancelled",
};

/** Statuses that represent a terminal (final) state. */
export const TERMINAL_STATUSES: EmergencyStatus[] = [
  "resolved",
  "expired",
  "cancelled",
];

/** Statuses that represent active response. */
export const ACTIVE_STATUSES: EmergencyStatus[] = [
  "accepted",
  "assigned",
  "dispatched",
];
