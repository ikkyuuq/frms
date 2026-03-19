/**
 * IoT device and sensor-reading types for the FRMS web dashboard.
 *
 * Devices are field-deployed sensor stations that stream readings
 * (water level, temperature, humidity, rain detection, etc.) to the
 * backend. These types model the device registry and the time-series
 * data it produces.
 */

/** Geographic coordinates of a deployed sensor device. */
export interface DeviceLocation {
  latitude: number;
  longitude: number;
}

/**
 * Legacy device metadata fields retained for backward compatibility
 * during the threshold-migration rollout.
 */
export interface DeviceMetadata {
  /** @deprecated Use {@link DeviceThreshold} instead. */
  water_level_threshold?: number;

  /** @deprecated Rain detection is now configured per-reading alert logic. */
  rain_detection_enabled?: boolean;

  /** @deprecated Notification radius is managed at the user/authority level. */
  notify_radius?: number;
}

/**
 * Water-level thresholds that map raw sensor values to alert severities.
 *
 * When a reading's `water_level` exceeds one of these bounds the backend
 * generates an alert at the corresponding severity.
 */
export interface DeviceThreshold {
  /** Water level (cm) that triggers a **danger** alert. */
  danger?: number;

  /** Water level (cm) that triggers an **info** alert. */
  info?: number;

  /** Water level (cm) considered **safe** (no alert). */
  safe?: number;
}

/** Current operational status of a sensor device. */
export type DeviceStatus = "active" | "inactive" | "maintenance";

/** Air-quality classification returned by supported sensors. */
export type AirQualityLevel = "normal" | "moderate" | "unhealthy" | "very unhealthy";

/**
 * A field-deployed IoT sensor device registered in the FRMS platform.
 */
export interface Device {
  /** Unique device record identifier (UUID). */
  id: string;

  /** Hardware device ID reported by the sensor firmware. */
  device_id: string;

  /** Last known GPS coordinates of the device. */
  location: DeviceLocation;

  /** Operational status of the device. */
  status: DeviceStatus;

  /** Water-level alert thresholds, if configured. */
  threshold?: DeviceThreshold;

  /** Legacy metadata fields (see {@link DeviceMetadata}). */
  metadata?: DeviceMetadata;

  /** ISO-8601 timestamp when the device was registered. */
  created_at: string;

  /** ISO-8601 timestamp of the last device record update. */
  updated_at: string;

  /** ISO-8601 timestamp of the last heartbeat / reading received. */
  last_seen_at?: string;
}

/**
 * A single time-series data point emitted by a sensor device.
 *
 * Not all sensor fields are populated on every reading — availability
 * depends on the hardware capabilities and firmware version.
 */
export interface DeviceReading {
  /** Auto-incrementing reading identifier. */
  id: number;

  /** The device that produced this reading. */
  device_id: string;

  /** ISO-8601 timestamp at which the sample was taken. */
  timestamp: string;

  /** Number of raw samples averaged into this reading. */
  sample_count?: number;

  /** Temperature (°C) from the BME280 sensor. */
  temperature_bme?: number;

  /** Relative humidity (%) from the BME280 sensor. */
  humidity_bme?: number;

  /** Temperature (°C) from the DHT sensor. */
  temperature_dht?: number;

  /** Relative humidity (%) from the DHT sensor. */
  humidity_dht?: number;

  /** Air-quality classification from a supported gas sensor. */
  air_quality?: AirQualityLevel;

  /** Atmospheric pressure (hPa). */
  pressure?: number;

  /** Distance (cm) from the ultrasonic sensor to the water surface. */
  water_surface_distance?: number;

  /** Derived water level (cm) after calibration. */
  water_level?: number;

  /** Water flow rate (L/min) from a flow sensor, if equipped. */
  water_flow_rate?: number;

  /** Whether rain was detected during this sample window. */
  rain_detected?: boolean;

  /** Rain intensity score (sensor-specific scale). */
  rain_intensity?: number;

  /** Cumulative rain accumulation (mm) since the last reset. */
  rain_accumulation?: number;

  /** Unparsed sensor payload for forward-compatible fields. */
  raw_data?: Record<string, unknown>;

  /** Alert severity that was evaluated for this reading, if any. */
  alert_severity?: string;

  /** ISO-8601 timestamp when the reading was persisted server-side. */
  created_at: string;
}
