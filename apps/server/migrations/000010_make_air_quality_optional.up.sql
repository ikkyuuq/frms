-- =============================================================================
-- Migration: 000010_make_air_quality_optional
-- Direction: UP
-- Description: Makes the air_quality column nullable in device_readings.
--
-- Affects: device_readings
--   - Drops DEFAULT 'normal' from air_quality
--   - Drops NOT NULL constraint
--
-- Rationale: Not all devices report air quality; the column should be optional.
-- Uses a safe DO block that checks column existence before altering.
-- =============================================================================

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
