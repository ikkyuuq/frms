-- =============================================================================
-- Migration: 000003_device_readings_bme_dht
-- Direction: DOWN
-- Description: Reverts BME/DHT sensor split back to single temperature/humidity columns.
--
-- Actions:
--   - Re-adds temperature and humidity columns
--   - Restores data from BME columns (temperature_bme -> temperature, etc.)
--   - Drops all four BME/DHT columns
-- =============================================================================

-- Rollback BME/DHT split back to single temperature/humidity columns

-- 1. Re-add original columns
ALTER TABLE device_readings ADD COLUMN IF NOT EXISTS temperature DOUBLE PRECISION;
ALTER TABLE device_readings ADD COLUMN IF NOT EXISTS humidity DOUBLE PRECISION;

-- 2. Restore data from BME columns
UPDATE device_readings
SET temperature = temperature_bme,
    humidity    = humidity_bme
WHERE temperature_bme IS NOT NULL OR humidity_bme IS NOT NULL;

-- 3. Drop BME/DHT columns
ALTER TABLE device_readings DROP COLUMN IF EXISTS temperature_bme;
ALTER TABLE device_readings DROP COLUMN IF EXISTS humidity_bme;
ALTER TABLE device_readings DROP COLUMN IF EXISTS temperature_dht;
ALTER TABLE device_readings DROP COLUMN IF EXISTS humidity_dht;
