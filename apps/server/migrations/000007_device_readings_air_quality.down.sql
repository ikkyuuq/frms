-- Remove air_quality telemetry field from device readings

ALTER TABLE device_readings
DROP COLUMN IF EXISTS air_quality;
