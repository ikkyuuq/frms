package model

import (
	"encoding/json"
	"fmt"
	"time"
)

// DeviceStatus represents the operational state of an IoT sensor device.
type DeviceStatus string

// AirQuality categorizes ambient air quality readings from onboard sensors.
type AirQuality string

const (
	// DeviceStatusActive indicates the device is online and reporting telemetry.
	DeviceStatusActive DeviceStatus = "active"
	// DeviceStatusInactive indicates the device is offline or has not reported within the expected interval.
	DeviceStatusInactive DeviceStatus = "inactive"
	// DeviceStatusMaintenance indicates the device is temporarily taken out of service.
	DeviceStatusMaintenance DeviceStatus = "maintenance"
)

const (
	// AirQualityNormal indicates air quality is within acceptable limits.
	AirQualityNormal AirQuality = "normal"
	// AirQualityModerate indicates a mild degradation in air quality.
	AirQualityModerate AirQuality = "moderate"
	// AirQualityUnhealthy indicates air quality poses health risks for sensitive groups.
	AirQualityUnhealthy AirQuality = "unhealthy"
	// AirQualityVeryUnhealthy indicates air quality poses health risks for the general population.
	AirQualityVeryUnhealthy AirQuality = "very unhealthy"
)

// IsValid reports whether aq is a recognized AirQuality value.
func (aq AirQuality) IsValid() bool {
	switch aq {
	case AirQualityNormal, AirQualityModerate, AirQualityUnhealthy, AirQualityVeryUnhealthy:
		return true
	default:
		return false
	}
}

var validStatus = map[DeviceStatus]bool{
	DeviceStatusActive:      true,
	DeviceStatusInactive:    true,
	DeviceStatusMaintenance: true,
}

// UnmarshalJSON implements json.Unmarshaler, rejecting unknown device statuses.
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

// MarshalJSON implements json.Marshaler, emitting the status as a plain string.
func (ds DeviceStatus) MarshalJSON() ([]byte, error) {
	return json.Marshal(ds.String()) // or direct string(ds)
}

// String returns the string representation of the device status.
func (ds DeviceStatus) String() string {
	return string(ds)
}

// Threshold defines the alert-level boundaries for water-related sensor readings.
// Danger, Info, and Safe represent ascending depth thresholds where the danger
// threshold is the closest (most critical) to the water surface.
type Threshold struct {
	Danger float64 `json:"danger"`
	Info   float64 `json:"info"`
	Safe   float64 `json:"safe"`
}

// IsConfigured returns true when all three thresholds are set and ordered
// correctly: danger < info < safe. An unconfigured threshold (all zeros)
// causes the system to skip per-device alert evaluation.
func (t Threshold) IsConfigured() bool {
	return t.Danger > 0 && t.Info > 0 && t.Safe > 0 && t.Danger < t.Info && t.Info < t.Safe
}

// Metadata holds per-device configuration for notification behavior and
// optional sensor features.
type Metadata struct {
	RainDetectionEnabled bool    `json:"rain_detection_enabled"`
	NotifyRadius         float64 `json:"notify_radius"`
}

// Device represents a deployed IoT sensor station with its location,
// operational status, and alert thresholds.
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

// DeviceReading stores a single telemetry snapshot from a device, including
// dual-sensor temperature/humidity (BME and DHT), atmospheric pressure,
// water surface distance, optional air quality and rain metrics, and the
// derived alert severity at the time of ingestion.
type DeviceReading struct {
	ID                   int64          `json:"id"`
	DeviceID             string         `json:"device_id"`
	Timestamp            time.Time      `json:"timestamp"`
	TemperatureBME       float64        `json:"temperature_bme"`
	HumidityBME          float64        `json:"humidity_bme"`
	TemperatureDHT       float64        `json:"temperature_dht"`
	HumidityDHT          float64        `json:"humidity_dht"`
	AirQuality           *AirQuality    `json:"air_quality,omitempty"`
	Pressure             float64        `json:"pressure"`
	WaterSurfaceDistance float64        `json:"water_surface_distance"`
	WaterFlowRate        *float64       `json:"water_flow_rate,omitempty"`
	RainDetected         bool           `json:"rain_detected"`
	RainIntensity        *float64       `json:"rain_intensity,omitempty"`
	RainAccumulation     *float64       `json:"rain_accumulation,omitempty"`
	RawData              map[string]any `json:"raw_data,omitempty"`
	AlertSeverity        *AlertSeverity `json:"alert_severity,omitempty"`
	SampleCount          int64          `json:"sample_count,omitempty"`
	CreatedAt            time.Time      `json:"created_at"`
}
