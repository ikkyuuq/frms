-- =============================================================================
-- Migration: 000011_device_distance_thresholds
-- Direction: DOWN
-- Description: Reverts distance-based thresholds and restores original column names.
--
-- Actions:
--   - Renames water_surface_distance back to water_level
--   - Restores water_level_threshold into devices.metadata from threshold.safe
--   - Drops the threshold column from devices
-- =============================================================================

-- Revert fixed threshold structure and restore water_level column

DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'device_readings'
      AND column_name = 'water_surface_distance'
  ) THEN
    ALTER TABLE device_readings
    RENAME COLUMN water_surface_distance TO water_level;
  END IF;
END $$;

DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'devices'
      AND column_name = 'threshold'
  ) THEN
    -- Restore legacy metadata key from threshold.safe before dropping threshold.
    UPDATE devices
    SET metadata = jsonb_set(
      COALESCE(metadata, '{}'::jsonb),
      '{water_level_threshold}',
      to_jsonb(COALESCE((threshold ->> 'safe')::double precision, 0)),
      true
    );

    ALTER TABLE devices
    DROP COLUMN threshold;
  END IF;
END $$;
