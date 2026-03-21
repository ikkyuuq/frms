package model

import "time"

type Notification struct {
	ID      string              `json:"id"`
	UserID  string              `json:"user_id"`
	AlertID string              `json:"alert_id"`
	Channel NotificationChannel `json:"channel"`
	Status  NotificationStatus  `json:"status"`
	IsRead  bool                `json:"is_read"`
	// SentAt is nil for pending entries and may remain nil for failed attempts.
	SentAt *time.Time `json:"sent_at,omitempty"`
	// ErrorMessage stores provider failure context for support/debug workflows.
	ErrorMessage string    `json:"error_message,omitempty"`
	CreatedAt    time.Time `json:"created_at"`
}

// NotificationWithAlert includes alert details for display in mobile app
type NotificationWithAlert struct {
	Notification
	Alert *Alert `json:"alert,omitempty"`
}

type NotificationChannel string

const (
	NotificationChannelFCM   NotificationChannel = "fcm"
	NotificationChannelEmail NotificationChannel = "email"
	NotificationChannelSMS   NotificationChannel = "sms"
	NotificationChannelWeb   NotificationChannel = "web"
)

type NotificationStatus string

const (
	// pending/sent/failed track dispatcher outcome, while delivered is reserved
	// for providers/channels that can emit downstream delivery receipts.
	NotificationStatusPending   NotificationStatus = "pending"
	NotificationStatusSent      NotificationStatus = "sent"
	NotificationStatusFailed    NotificationStatus = "failed"
	NotificationStatusDelivered NotificationStatus = "delivered"
)
