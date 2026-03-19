/**
 * Notification domain types for the FRMS web dashboard.
 *
 * Notifications are the delivery records that tie an {@link Alert}
 * to a specific user and delivery channel. They track the send
 * lifecycle so the UI can show delivery status and unread counts.
 */

import type { Alert } from "./alert";

/** Supported notification delivery channels. */
export type NotificationChannel = "fcm" | "email" | "sms" | "web";

/** Delivery lifecycle status of a notification. */
export type NotificationStatus = "pending" | "sent" | "failed" | "delivered";

/**
 * A single notification record linking an alert to a user via a
 * specific delivery channel.
 */
export interface Notification {
  /** Unique notification identifier (UUID). */
  id: string;

  /** Recipient user ID. */
  user_id: string;

  /** The alert that generated this notification. */
  alert_id: string;

  /** Delivery channel used for this notification. */
  channel: NotificationChannel;

  /** Current delivery status. */
  status: NotificationStatus;

  /** Whether the user has read/dismissed the notification. */
  is_read: boolean;

  /** ISO-8601 timestamp when the notification was sent. */
  sent_at?: string;

  /** Error details if delivery failed. */
  error_message?: string;

  /** ISO-8601 creation timestamp. */
  created_at: string;

  /** The full alert object, eagerly loaded for display. */
  alert: Alert;
}

/** Response payload containing the unread notification count. */
export interface UnreadCount {
  /** Number of unread notifications for the current user. */
  unread_count: number;
}
