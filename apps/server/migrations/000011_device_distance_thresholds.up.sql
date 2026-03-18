-- Introduce fixed threshold structure and distance-based reading column

DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM information_schema.tables
    WHERE table_schema = 'public'
      AND table_name = 'devices'
  ) THEN
    ALTER TABLE devices
    ADD COLUMN IF NOT EXISTS threshold JSONB NOT NULL DEFAULT '{"danger":0,"info":0,"safe":0}'::jsonb;

    -- Backfill threshold from legacy metadata when available.
    UPDATE devices
    SET threshold = jsonb_build_object(
      'danger', GREATEST(COALESCE((metadata ->> 'water_level_threshold')::double precision, 0) * 0.40, 0),
      'info', GREATEST(COALESCE((metadata ->> 'water_level_threshold')::double precision, 0) * 0.70, 0),
      'safe', GREATEST(COALESCE((metadata ->> 'water_level_threshold')::double precision, 0), 0)
    )
    WHERE metadata ? 'water_level_threshold'
      AND (threshold IS NULL OR threshold = '{}'::jsonb OR threshold = '{"danger":0,"info":0,"safe":0}'::jsonb);

    -- Remove legacy threshold from metadata payload.
    UPDATE devices
    SET metadata = metadata - 'water_level_threshold'
    WHERE metadata ? 'water_level_threshold';
  END IF;
END $$;

DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'users'
      AND column_name = 'min_alert_severity'
  ) THEN
    -- Normalize legacy severity value to the new 3-level model.
    UPDATE users
    SET min_alert_severity = 'danger'
    WHERE min_alert_severity = 'warning';
  END IF;
END $$;

DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'device_readings'
      AND column_name = 'water_level'
  ) THEN
    ALTER TABLE device_readings
    RENAME COLUMN water_level TO water_surface_distance;
  END IF;
END $$;
