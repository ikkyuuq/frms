export interface DeviceLocation {
  latitude: number;
  longitude: number;
}

export interface DeviceMetadata {
  // Legacy field kept for backward compatibility during migration.
  water_level_threshold?: number;
  rain_detection_enabled?: boolean;
  notify_radius?: number;
}

export interface DeviceThreshold {
  danger?: number;
  info?: number;
  safe?: number;
}

export interface Device {
  id: string;
  device_id: string;
  location: DeviceLocation;
  status: "active" | "inactive" | "maintenance";
  threshold?: DeviceThreshold;
  metadata?: DeviceMetadata;
  created_at: string;
  updated_at: string;
  last_seen_at?: string;
}

export interface DeviceReading {
  id: number;
  device_id: string;
  timestamp: string;
  sample_count?: number;
  temperature_bme?: number;
  humidity_bme?: number;
  temperature_dht?: number;
  humidity_dht?: number;
  air_quality?: "normal" | "moderate" | "unhealthy" | "very unhealthy";
  pressure?: number;
  water_surface_distance?: number;
  // Legacy alias kept while older dashboards still consume water_level.
  water_level?: number;
  water_flow_rate?: number;
  rain_detected?: boolean;
  rain_intensity?: number;
  rain_accumulation?: number;
  raw_data?: Record<string, unknown>;
  alert_severity?: string;
  created_at: string;
}
