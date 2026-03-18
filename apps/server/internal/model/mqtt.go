package model

import (
	"time"
)

// TelemetryPayload represents the expected JSON structure from LoRa sensors
type TelemetryPayload struct {
	DeviceID             string        `json:"device_id"`
	Timestamp            *time.Time    `json:"timestamp,omitempty"`
	TemperatureBME       float64       `json:"temperature_bme"`
	HumidityBME          float64       `json:"humidity_bme"`
	TemperatureDHT       float64       `json:"temperature_dht"`
	HumidityDHT          float64       `json:"humidity_dht"`
	AirQuality           *AirQuality   `json:"air_quality,omitempty"`
	Pressure             float64       `json:"pressure"`
	WaterSurfaceDistance *float64      `json:"water_surface_distance"`
	RainDetected         bool          `json:"rain_detected"`
	Severity             AlertSeverity `json:"alert_severity,omitempty"`
}

type ConfigurePayload struct {
	DeviceID  string       `json:"device_id"`
	Status    DeviceStatus `json:"status"` // active, maintenance, inactive
	Location  *Location    `json:"location"`
	Threshold *Threshold   `json:"threshold"`
	Metadata  *Metadata    `json:"metadata"`
}
