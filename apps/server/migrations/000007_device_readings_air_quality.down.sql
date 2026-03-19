-- =============================================================================
-- Migration: 000007_device_readings_air_quality
-- Direction: DOWN
-- Description: Removes the air_quality column from device_readings.
--
-- Affects: device_readings
--   - Drops: air_quality
-- =============================================================================

-- Remove air_quality telemetry field from device readings

ALTER TABLE device_readings
DROP COLUMN IF EXISTS air_quality;
