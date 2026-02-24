-- Split single temperature/humidity columns into BME (indoor) and DHT (outdoor) sensor readings
-- Migration: 000003_device_readings_bme_dht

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
