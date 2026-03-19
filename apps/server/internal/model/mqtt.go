package model

import (
	"time"
)

// TelemetryPayload represents the inbound JSON structure published by LoRa
// sensor devices over MQTT. It captures dual-sensor readings (BME/DHT),
// atmospheric pressure, water surface distance, rain detection, and an
// optional severity hint computed by the device firmware.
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

// ConfigurePayload carries device configuration updates delivered over MQTT.
// All fields except DeviceID are optional; only provided fields are applied
// to the target device record.
type ConfigurePayload struct {
	DeviceID  string       `json:"device_id"`
	Status    DeviceStatus `json:"status"` // active, maintenance, inactive
	Location  *Location    `json:"location"`
	Threshold *Threshold   `json:"threshold"`
	Metadata  *Metadata    `json:"metadata"`
}
