-- =============================================================================
-- Migration: 000010_make_air_quality_optional
-- Direction: DOWN
-- Description: Restores air_quality as a required column with default value.
--
-- Affects: device_readings
--   - Backfills NULL air_quality values to 'normal'
--   - Sets DEFAULT 'normal'
--   - Re-adds NOT NULL constraint
-- =============================================================================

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
