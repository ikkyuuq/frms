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
	AirQualityNormal        AirQuality = "normal"
	AirQualityModerate      AirQuality = "moderate"
	AirQualityUnhealthy     AirQuality = "unhealthy"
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

type Metadata struct {
	WaterLevelThreshold  float64 `json:"water_level_threshold"`
	RainDetectionEnabled bool    `json:"rain_detection_enabled"`
	NotifyRadius         float64 `json:"notify_radius"`
}

type Device struct {
	ID         string       `json:"id"`
	DeviceID   string       `json:"device_id"`
	Location   Location     `json:"location"`
	Status     DeviceStatus `json:"status"`
	Metadata   Metadata     `json:"metadata"`
	CreatedAt  time.Time    `json:"created_at"`
	UpdatedAt  time.Time    `json:"updated_at"`
	LastSeenAt *time.Time   `json:"last_seen_at,omitempty"`
}

type DeviceReading struct {
	ID               int64          `json:"id"`
	DeviceID         string         `json:"device_id"`
	Timestamp        time.Time      `json:"timestamp"`
	TemperatureBME   float64        `json:"temperature_bme"`
	HumidityBME      float64        `json:"humidity_bme"`
	TemperatureDHT   float64        `json:"temperature_dht"`
	HumidityDHT      float64        `json:"humidity_dht"`
	AirQuality       *AirQuality    `json:"air_quality,omitempty"`
	Pressure         float64        `json:"pressure"`
	WaterLevel       float64        `json:"water_level"`
	WaterFlowRate    *float64       `json:"water_flow_rate,omitempty"`
	RainDetected     bool           `json:"rain_detected"`
	RainIntensity    *float64       `json:"rain_intensity,omitempty"`
	RainAccumulation *float64       `json:"rain_accumulation,omitempty"`
	RawData          map[string]any `json:"raw_data,omitempty"`
	AlertSeverity    *AlertSeverity `json:"alert_severity,omitempty"`
	CreatedAt        time.Time      `json:"created_at"`
}
