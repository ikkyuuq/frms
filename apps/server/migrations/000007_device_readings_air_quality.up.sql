-- Add air_quality telemetry field to device readings
-- Allowed values follow IoT payload contract

ALTER TABLE device_readings
ADD COLUMN IF NOT EXISTS air_quality VARCHAR(32) NOT NULL DEFAULT 'normal'
CHECK (air_quality IN ('normal', 'moderate', 'unhealthy', 'very unhealthy'));
