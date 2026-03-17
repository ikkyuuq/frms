-- Revert air_quality in device_readings to required with default

DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'device_readings'
      AND column_name = 'air_quality'
  ) THEN
    UPDATE device_readings
    SET air_quality = 'normal'
    WHERE air_quality IS NULL;

    ALTER TABLE device_readings
    ALTER COLUMN air_quality SET DEFAULT 'normal';

    ALTER TABLE device_readings
    ALTER COLUMN air_quality SET NOT NULL;
  END IF;
END $$;
