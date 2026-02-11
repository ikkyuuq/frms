package model

import "time"

type Alert struct {
	ID             string         `json:"id"`
	Event          AlertEvent     `json:"event"`
	Severity       AlertSeverity  `json:"severity"`
	Source         string         `json:"source"` // device_id or user_id
	Location       *Location      `json:"location"`
	Status         AlertStatus    `json:"status"`
	Message        string         `json:"message"`
	Metadata       map[string]any `json:"metadata,omitempty"`
	CreatedAt      time.Time      `json:"created_at"`
	UpdatedAt      time.Time      `json:"updated_at"`
	ExcludeUserIDs []string       `json:"-"`
}

type Location struct {
	Latitude  float64 `json:"latitude"`
	Longitude float64 `json:"longitude"`
}

type AlertStatus string

const (
	AlertStatusPending   AlertStatus = "pending"
	AlertStatusActive    AlertStatus = "active"
	AlertStatusResolved  AlertStatus = "resolved"
	AlertStatusDismissed AlertStatus = "dismissed"
)

type AlertSeverity string

const (
	AlertSeverityInfo     AlertSeverity = "info"
	AlertSeverityWarning  AlertSeverity = "warning"
	AlertSeverityDanger   AlertSeverity = "danger"
	AlertSeverityCritical AlertSeverity = "critical"
)

type AlertEvent string

const (
	AlertEventFlood     AlertEvent = "flood"
	AlertEventRain      AlertEvent = "rain"
	AlertEventEmergency AlertEvent = "emergency"
)
