package model

import (
	"encoding/json"
	"fmt"
	"time"
)

type DeviceStatus string

type AirQuality string

const (
	DeviceStatusActive      DeviceStatus = "active"
	DeviceStatusInactive    DeviceStatus = "inactive"
	DeviceStatusMaintenance DeviceStatus = "maintenance"
)

const (
	AirQualityNormal    AirQuality = "normal"
	AirQualityModerate  AirQuality = "moderate"
	AirQualityUnhealthy AirQuality = "unhealthy"
	// Keep legacy string with a space for backward compatibility with existing
	// persisted readings and dashboard filters.
	AirQualityVeryUnhealthy AirQuality = "very unhealthy"
)

func (aq AirQuality) IsValid() bool {
	switch aq {
	case AirQualityNormal, AirQualityModerate, AirQualityUnhealthy, AirQualityVeryUnhealthy:
		return true
	default:
		return false
	}
}

var validStatus = map[DeviceStatus]bool{
	// Map lookup keeps JSON validation O(1) in hot ingest paths.
	DeviceStatusActive:      true,
	DeviceStatusInactive:    true,
	DeviceStatusMaintenance: true,
}

func (ds *DeviceStatus) UnmarshalJSON(data []byte) error {
	var s string
	if err := json.Unmarshal(data, &s); err != nil {
		return err
	}

	if !validStatus[DeviceStatus(s)] {
		return fmt.Errorf("invalid DeviceStatus: %q (active, inactive, maintenance)", s)
	}

	*ds = DeviceStatus(s)
	return nil
}

func (ds DeviceStatus) MarshalJSON() ([]byte, error) {
	return json.Marshal(ds.String()) // or direct string(ds)
}

func (ds DeviceStatus) String() string {
	return string(ds)
}

type Threshold struct {
	Danger float64 `json:"danger"`
	Info   float64 `json:"info"`
	Safe   float64 `json:"safe"`
}

func (t Threshold) IsConfigured() bool {
	// Strict ordering prevents ambiguous ranges where one reading could map to
	// multiple severities.
	return t.Danger > 0 && t.Info > 0 && t.Safe > 0 && t.Danger < t.Info && t.Info < t.Safe
}

type Metadata struct {
	RainDetectionEnabled bool    `json:"rain_detection_enabled"`
	NotifyRadius         float64 `json:"notify_radius"`
}

type Device struct {
	ID         string       `json:"id"`
	DeviceID   string       `json:"device_id"`
	Location   Location     `json:"location"`
	Status     DeviceStatus `json:"status"`
	Threshold  Threshold    `json:"threshold"`
	Metadata   Metadata     `json:"metadata"`
	CreatedAt  time.Time    `json:"created_at"`
	UpdatedAt  time.Time    `json:"updated_at"`
	LastSeenAt *time.Time   `json:"last_seen_at,omitempty"`
}

type DeviceReading struct {
	ID                   int64       `json:"id"`
	DeviceID             string      `json:"device_id"`
	Timestamp            time.Time   `json:"timestamp"`
	TemperatureBME       float64     `json:"temperature_bme"`
	HumidityBME          float64     `json:"humidity_bme"`
	TemperatureDHT       float64     `json:"temperature_dht"`
	HumidityDHT          float64     `json:"humidity_dht"`
	AirQuality           *AirQuality `json:"air_quality,omitempty"`
	Pressure             float64     `json:"pressure"`
	WaterSurfaceDistance float64     `json:"water_surface_distance"`
	WaterFlowRate        *float64    `json:"water_flow_rate,omitempty"`
	RainDetected         bool        `json:"rain_detected"`
	RainIntensity        *float64    `json:"rain_intensity,omitempty"`
	RainAccumulation     *float64    `json:"rain_accumulation,omitempty"`
	// RawData preserves forward compatibility for firmware fields not yet modeled.
	RawData       map[string]any `json:"raw_data,omitempty"`
	AlertSeverity *AlertSeverity `json:"alert_severity,omitempty"`
	SampleCount   int64          `json:"sample_count,omitempty"`
	CreatedAt     time.Time      `json:"created_at"`
}
