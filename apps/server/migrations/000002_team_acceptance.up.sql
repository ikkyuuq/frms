-- =============================================================================
-- Migration: 000002_team_acceptance
-- Direction: UP
-- Description: Adds team acceptance workflow to the emergency lifecycle.
--
-- Changes to emergencies table:
--   - Updates status CHECK constraint (removes 'en_route', keeps 'on_scene')
--   - Renames accepted_by_team -> assigned_to_team (admin assigns a team)
--   - Renames assigned_to_user -> team_accepted_by (team lead accepts assignment)
--   - Adds team_accepted_at, team_rejected_at, team_rejection_reason columns
--   - Adds partial index on team_accepted_at
--
-- New status flow: pending -> accepted -> assigned -> dispatched -> on_scene -> resolved
-- =============================================================================

-- Refactor team acceptance and assignment status support

-- Update status constraint to match the new workflow:
-- requested(pending) -> accepted -> assigned -> dispatched -> on_scene -> resolved
ALTER TABLE emergencies DROP CONSTRAINT IF EXISTS emergencies_status_check;
ALTER TABLE emergencies ADD CONSTRAINT emergencies_status_check
    CHECK (status IN ('pending', 'accepted', 'assigned', 'dispatched', 'on_scene', 'resolved', 'expired', 'cancelled'));

-- 1. Rename unused/confusing columns from 000001_init.up.sql to match the workflow
-- The responder_admin assigns to a team, so 'accepted_by_team' becomes 'assigned_to_team'
ALTER TABLE emergencies RENAME COLUMN accepted_by_team TO assigned_to_team;
ALTER INDEX IF EXISTS idx_emergencies_team RENAME TO idx_emergencies_assigned_team;

-- The responder['lead'] accepts the assignment, so 'assigned_to_user' becomes 'team_accepted_by'
ALTER TABLE emergencies RENAME COLUMN assigned_to_user TO team_accepted_by;
ALTER INDEX IF EXISTS idx_emergencies_assigned RENAME TO idx_emergencies_team_accepted_by;

-- 2. Add team acceptance/rejection timestamps and reason
ALTER TABLE emergencies ADD COLUMN IF NOT EXISTS team_accepted_at TIMESTAMPTZ;
ALTER TABLE emergencies ADD COLUMN IF NOT EXISTS team_rejected_at TIMESTAMPTZ;
ALTER TABLE emergencies ADD COLUMN IF NOT EXISTS team_rejection_reason TEXT;

-- Create new indexes
CREATE INDEX IF NOT EXISTS idx_emergencies_team_accepted_at ON emergencies(team_accepted_at) WHERE team_accepted_at IS NOT NULL;

-- 3. Add comments for clarity
COMMENT ON COLUMN emergencies.assigned_to_team IS 'Team ID assigned to respond to the emergency by the responder admin';
COMMENT ON COLUMN emergencies.team_accepted_by IS 'User ID of team lead who accepted the emergency assignment';
COMMENT ON COLUMN emergencies.team_accepted_at IS 'Timestamp when team lead accepted the emergency assignment';
COMMENT ON COLUMN emergencies.team_rejected_at IS 'Timestamp when team lead rejected the emergency assignment';
COMMENT ON COLUMN emergencies.team_rejection_reason IS 'Reason for rejection if team lead declined';
