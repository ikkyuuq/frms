package model

import "time"

// Notification represents a single delivery of an alert to a user through
// one of the supported channels. Status tracks the delivery lifecycle from
// pending through sent/delivered or failure.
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

// NotificationWithAlert extends Notification with the associated Alert data,
// used for displaying full alert context in mobile and web clients.
type NotificationWithAlert struct {
	Notification
	Alert *Alert `json:"alert,omitempty"`
}

// NotificationChannel specifies the delivery medium for a notification.
type NotificationChannel string

const (
	// NotificationChannelFCM delivers via Firebase Cloud Messaging (push).
	NotificationChannelFCM NotificationChannel = "fcm"
	// NotificationChannelEmail delivers via SMTP.
	NotificationChannelEmail NotificationChannel = "email"
	// NotificationChannelSMS delivers via a telephony gateway.
	NotificationChannelSMS NotificationChannel = "sms"
	// NotificationChannelWeb delivers to the in-app web notification center.
	NotificationChannelWeb NotificationChannel = "web"
)

// NotificationStatus tracks the delivery state of a notification.
type NotificationStatus string

const (
	// NotificationStatusPending indicates the notification is queued for delivery.
	NotificationStatusPending NotificationStatus = "pending"
	// NotificationStatusSent indicates the notification was accepted by the provider.
	NotificationStatusSent NotificationStatus = "sent"
	// NotificationStatusFailed indicates delivery failed after exhausting retries.
	NotificationStatusFailed NotificationStatus = "failed"
	// NotificationStatusDelivered indicates the provider confirmed delivery to the device.
	NotificationStatusDelivered NotificationStatus = "delivered"
)
