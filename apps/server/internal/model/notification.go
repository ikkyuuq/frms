package model

import "time"

type Notification struct {
	ID           string              `json:"id"`
	UserID       string              `json:"user_id"`
	AlertID      string              `json:"alert_id"`
	Channel      NotificationChannel `json:"channel"`
	Status       NotificationStatus  `json:"status"`
	IsRead       bool                `json:"is_read"`
	SentAt       *time.Time          `json:"sent_at,omitempty"`
	ErrorMessage string              `json:"error_message,omitempty"`
	CreatedAt    time.Time           `json:"created_at"`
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
	NotificationStatusPending   NotificationStatus = "pending"
	NotificationStatusSent      NotificationStatus = "sent"
	NotificationStatusFailed    NotificationStatus = "failed"
	NotificationStatusDelivered NotificationStatus = "delivered"
)
