package model

import "time"

// AlertSourceType maps to the alerts.source_type column.
// The DB enforces CHECK (source_type IN ('device', 'user', 'system')).
type AlertSourceType string

const (
	AlertSourceTypeDevice AlertSourceType = "device"
	AlertSourceTypeUser   AlertSourceType = "user"
	AlertSourceTypeSystem AlertSourceType = "system"
)

type Alert struct {
	ID         string          `json:"id"`
	Event      AlertEvent      `json:"event"`
	Severity   AlertSeverity   `json:"severity"`
	Source     string          `json:"source"`      // UUID: device_id, user_id, or system entity id
	SourceType AlertSourceType `json:"source_type"` // discriminator: 'device' | 'user' | 'system'
	Location   *Location       `json:"location"`
	Status     AlertStatus     `json:"status"`
	Message    string          `json:"message"`
	Metadata   map[string]any  `json:"metadata,omitempty"`
	CreatedAt  time.Time       `json:"created_at"`
	UpdatedAt  time.Time       `json:"updated_at"`
	// ExcludeUserIDs is transient delivery control and intentionally not exposed
	// in API responses or persisted with the alert payload.
	ExcludeUserIDs []string `json:"-"`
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
	AlertSeverityDanger   AlertSeverity = "danger"
	AlertSeverityCritical AlertSeverity = "critical"
)

type AlertEvent string

const (
	AlertEventFlood     AlertEvent = "flood"
	AlertEventRain      AlertEvent = "rain"
	AlertEventEmergency AlertEvent = "emergency"
)
