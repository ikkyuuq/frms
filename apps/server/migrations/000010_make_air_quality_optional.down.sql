-- Revert air_quality in device_readings to required with default

UPDATE device_readings
SET air_quality = 'normal'
WHERE air_quality IS NULL;

ALTER TABLE device_readings
ALTER COLUMN IF EXISTS air_quality SET DEFAULT 'normal';

ALTER TABLE device_readings
ALTER COLUMN IF EXISTS air_quality SET NOT NULL;
