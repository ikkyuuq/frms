-- Make air_quality optional in device_readings

DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'device_readings'
      AND column_name = 'air_quality'
  ) THEN
    ALTER TABLE device_readings
    ALTER COLUMN air_quality DROP DEFAULT;

    ALTER TABLE device_readings
    ALTER COLUMN air_quality DROP NOT NULL;
  END IF;
END $$;
