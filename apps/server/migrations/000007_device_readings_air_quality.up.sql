-- =============================================================================
-- Migration: 000007_device_readings_air_quality
-- Direction: UP
-- Description: Adds air quality classification column to device_readings.
--
-- Affects: device_readings
--   - Adds: air_quality (VARCHAR(32), NOT NULL, DEFAULT 'normal')
--   - Allowed values: 'normal', 'moderate', 'unhealthy', 'very unhealthy'
--   - Follows IoT device payload contract for AQI classification
-- =============================================================================

-- Add air_quality telemetry field to device readings

ALTER TABLE device_readings
ADD COLUMN IF NOT EXISTS air_quality VARCHAR(32) NOT NULL DEFAULT 'normal'
CHECK (air_quality IN ('normal', 'moderate', 'unhealthy', 'very unhealthy'));
