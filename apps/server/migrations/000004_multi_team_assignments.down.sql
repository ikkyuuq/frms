-- =============================================================================
-- Migration: 000004_multi_team_assignments
-- Direction: DOWN
-- Description: Reverts multi-team assignments back to single-team columns on emergencies.
--
-- Actions:
--   - Restores 'on_scene' in the status CHECK constraint
--   - Re-adds single-team columns to emergencies table
--   - Migrates data back from junction table (takes first assignment per emergency)
--   - Recreates original indexes
--   - Drops emergency_team_assignments table
-- =============================================================================

-- Rollback multi-team assignments back to single-team columns

-- 1. Re-add on_scene to status constraint
ALTER TABLE emergencies DROP CONSTRAINT IF EXISTS emergencies_status_check;
ALTER TABLE emergencies ADD CONSTRAINT emergencies_status_check
    CHECK (status IN ('pending', 'accepted', 'assigned', 'dispatched', 'on_scene', 'resolved', 'expired', 'cancelled'));

-- 2. Re-add old single-team columns
ALTER TABLE emergencies ADD COLUMN IF NOT EXISTS assigned_to_team UUID REFERENCES teams(id);
ALTER TABLE emergencies ADD COLUMN IF NOT EXISTS team_accepted_by UUID REFERENCES users(id);
ALTER TABLE emergencies ADD COLUMN IF NOT EXISTS team_accepted_at TIMESTAMPTZ;
ALTER TABLE emergencies ADD COLUMN IF NOT EXISTS team_rejected_at TIMESTAMPTZ;
ALTER TABLE emergencies ADD COLUMN IF NOT EXISTS team_rejection_reason TEXT;

-- 3. Migrate data back from junction table (take first assignment per emergency)
UPDATE emergencies e
SET assigned_to_team = eta.team_id,
    team_accepted_by = eta.accepted_by,
    team_accepted_at = eta.accepted_at,
    team_rejected_at = eta.rejected_at,
    team_rejection_reason = eta.rejection_reason
FROM (
    SELECT DISTINCT ON (emergency_id) *
    FROM emergency_team_assignments
    ORDER BY emergency_id, assigned_at ASC
) eta
WHERE e.id = eta.emergency_id;

-- 4. Re-create old indexes
CREATE INDEX IF NOT EXISTS idx_emergencies_assigned_team ON emergencies(assigned_to_team);
CREATE INDEX IF NOT EXISTS idx_emergencies_team_accepted_by ON emergencies(team_accepted_by);
CREATE INDEX IF NOT EXISTS idx_emergencies_team_accepted_at ON emergencies(team_accepted_at) WHERE team_accepted_at IS NOT NULL;

-- 5. Drop junction table
DROP TABLE IF EXISTS emergency_team_assignments;
