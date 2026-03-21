import type { Alert } from "./alert";

export interface Notification {
  id: string;
  user_id: string;
  alert_id: string;
  channel: "fcm" | "email" | "sms" | "web";
  status: "pending" | "sent" | "failed" | "delivered";
  is_read: boolean;
  sent_at?: string;
  error_message?: string;
  created_at: string;
  // Embedded alert payload is returned by joined notification endpoints.
  alert: Alert;
}

export interface UnreadCount {
  unread_count: number;
}
