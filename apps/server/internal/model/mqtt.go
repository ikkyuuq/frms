package model

import (
	"time"
)

// TelemetryPayload represents the expected JSON structure from LoRa sensors
type TelemetryPayload struct {
	DeviceID     string        `json:"device_id"`
	Timestamp    *time.Time    `json:"timestamp,omitempty"`
	Temperature  float64       `json:"temperature"`
	Humidity     float64       `json:"humidity"`
	Pressure     float64       `json:"pressure"`
	WaterLevel   float64       `json:"water_level"`
	RainDetected bool          `json:"rain_detected"`
	Severity     AlertSeverity `json:"alert_severity,omitempty"`
}

type StatusPayload struct {
	DeviceID string       `json:"device_id"`
	Status   DeviceStatus `json:"status"` // active, maintenance, inactive
	Location *Location    `json:"location"`
	Metadata *Metadata    `json:"metadata"`
}

type FirebaseTelemetryPayload struct {
	DeviceID     string        `json:"device_id"`
	Timestamp    *time.Time    `json:"timestamp,omitempty"`
	Temperature  float64       `json:"temperature"`
	Humidity     float64       `json:"humidity"`
	Pressure     float64       `json:"pressure"`
	WaterLevel   float64       `json:"water_level"`
	RainDetected bool          `json:"rain_detected"`
	Severity     AlertSeverity `json:"alert_severity"`
}
