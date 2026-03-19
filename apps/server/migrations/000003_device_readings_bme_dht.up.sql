-- =============================================================================
-- Migration: 000003_device_readings_bme_dht
-- Direction: UP
-- Description: Splits device_readings telemetry into separate BME and DHT sensor columns.
--
-- Affects: device_readings
--   - Adds: temperature_bme, humidity_bme, temperature_dht, humidity_dht
--   - Migrates existing temperature/humidity data into BME columns
--   - Drops: temperature, humidity (original single-value columns)
--
-- Rationale: Devices report both indoor (BME280) and outdoor (DHT22) readings
--   simultaneously. Separate columns allow storing both sensor types per reading.
-- =============================================================================

-- Split single temperature/humidity columns into BME (indoor) and DHT (outdoor) sensor readings

-- 1. Add new BME/DHT columns
ALTER TABLE device_readings ADD COLUMN IF NOT EXISTS temperature_bme DOUBLE PRECISION;
ALTER TABLE device_readings ADD COLUMN IF NOT EXISTS humidity_bme DOUBLE PRECISION;
ALTER TABLE device_readings ADD COLUMN IF NOT EXISTS temperature_dht DOUBLE PRECISION;
ALTER TABLE device_readings ADD COLUMN IF NOT EXISTS humidity_dht DOUBLE PRECISION;

-- 2. Migrate existing data: copy old values into BME columns as default
UPDATE device_readings
SET temperature_bme = temperature,
    humidity_bme    = humidity
WHERE temperature IS NOT NULL OR humidity IS NOT NULL;

-- 3. Drop old columns
ALTER TABLE device_readings DROP COLUMN IF EXISTS temperature;
ALTER TABLE device_readings DROP COLUMN IF EXISTS humidity;
