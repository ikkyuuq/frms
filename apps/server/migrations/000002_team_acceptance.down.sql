-- =============================================================================
-- Migration: 000002_team_acceptance
-- Direction: DOWN
-- Description: Reverts the team acceptance workflow changes.
--
-- Actions:
--   - Removes column comments on assigned_to_team, team_accepted_by, etc.
--   - Drops team_accepted_at/rejected_at/rejection_reason columns and index
--   - Renames team_accepted_by back to assigned_to_user
--   - Renames assigned_to_team back to accepted_by_team
--   - Restores original status CHECK constraint (with 'en_route')
-- =============================================================================

-- Rollback team acceptance and assignment status support

-- Remove comments
COMMENT ON COLUMN emergencies.assigned_to_team IS NULL;
COMMENT ON COLUMN emergencies.team_accepted_by IS NULL;
COMMENT ON COLUMN emergencies.team_accepted_at IS NULL;
COMMENT ON COLUMN emergencies.team_rejected_at IS NULL;
COMMENT ON COLUMN emergencies.team_rejection_reason IS NULL;

-- 1. Remove new team acceptance fields and index
DROP INDEX IF EXISTS idx_emergencies_team_accepted_at;

ALTER TABLE emergencies DROP COLUMN IF EXISTS team_rejection_reason;
ALTER TABLE emergencies DROP COLUMN IF EXISTS team_rejected_at;
ALTER TABLE emergencies DROP COLUMN IF EXISTS team_accepted_at;

-- 2. Rename 'team_accepted_by' back to 'assigned_to_user'
ALTER TABLE emergencies RENAME COLUMN team_accepted_by TO assigned_to_user;
ALTER INDEX IF EXISTS idx_emergencies_team_accepted_by RENAME TO idx_emergencies_assigned;

-- 3. Rename 'assigned_to_team' back to 'accepted_by_team'
ALTER TABLE emergencies RENAME COLUMN assigned_to_team TO accepted_by_team;
ALTER INDEX IF EXISTS idx_emergencies_assigned_team RENAME TO idx_emergencies_team;

-- 4. Revert status constraint back to 000001_init.up.sql values
ALTER TABLE emergencies DROP CONSTRAINT IF EXISTS emergencies_status_check;
ALTER TABLE emergencies ADD CONSTRAINT emergencies_status_check
    CHECK (status IN (
        'pending', 'accepted', 'assigned', 'dispatched',
        'en_route', 'on_scene', 'resolved', 'expired', 'cancelled'
    ));
