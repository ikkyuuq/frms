/**
 * Alert domain types for the FRMS web dashboard.
 *
 * Alerts are generated when sensor readings or external sources detect
 * flood-risk conditions. They carry severity, lifecycle status, and
 * optional geo-location so the dashboard can render them on maps and
 * in notification feeds.
 */

/** Geographic coordinates attached to an alert. */
export interface AlertLocation {
  latitude: number;
  longitude: number;
}

/**
 * A flood-risk alert produced by sensors, manual reports, or external
 * data providers.
 */
export interface Alert {
  /** Unique alert identifier (UUID). */
  id: string;

  /** The kind of environmental event that triggered the alert. */
  event: "flood" | "rain" | "emergency";

  /** Severity level used to prioritise UI rendering and notifications. */
  severity: "info" | "danger" | "critical";

  /** Originator of the alert (e.g. device ID, weather service, manual). */
  source: string;

  /** Current lifecycle status of the alert. */
  status: "pending" | "active" | "resolved" | "dismissed";

  /** Human-readable alert description shown in dashboards. */
  message: string;

  /** Optional geographic location associated with the alert. */
  location?: AlertLocation;

  /** Arbitrary key-value metadata carried forward from the source. */
  metadata?: Record<string, unknown>;

  /** ISO-8601 timestamp when the alert was created. */
  created_at: string;

  /** ISO-8601 timestamp of the last status or field update. */
  updated_at: string;
}
