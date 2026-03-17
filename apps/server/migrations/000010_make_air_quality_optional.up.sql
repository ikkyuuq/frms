-- Make air_quality optional in device_readings

ALTER TABLE device_readings
ALTER COLUMN IF EXISTS air_quality DROP DEFAULT;

ALTER TABLE device_readings
ALTER COLUMN IF EXISTS air_quality DROP NOT NULL;
