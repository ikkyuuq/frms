-- =============================================================================
-- Migration: 000004_multi_team_assignments
-- Direction: UP
-- Description: Introduces multi-team emergency assignment support.
--
-- Creates: emergency_team_assignments (junction table)
--   - Links emergencies to multiple teams with per-team accept/reject tracking
--   - Columns: emergency_id, team_id, status, assigned_by, accepted_by, timestamps
--   - Unique constraint on (emergency_id, team_id)
--
-- Migrates existing single-team data from emergencies table into the junction table.
-- Drops legacy single-team columns: assigned_to_team, team_accepted_by,
--   team_accepted_at, team_rejected_at, team_rejection_reason, and related indexes.
--
-- Also removes 'on_scene' from the status constraint (merged into 'dispatched').
-- =============================================================================

-- Multi-team emergency assignments: one emergency can have multiple teams

-- 1. Create junction table for emergency <-> team assignments
CREATE TABLE emergency_team_assignments (
    id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    emergency_id     UUID NOT NULL REFERENCES emergencies(id) ON DELETE CASCADE,
    team_id          UUID NOT NULL REFERENCES teams(id) ON DELETE CASCADE,
    status           VARCHAR(20) NOT NULL DEFAULT 'pending'
                     CHECK (status IN ('pending', 'accepted', 'rejected')),
    assigned_by      UUID REFERENCES users(id),
    assigned_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    accepted_by      UUID REFERENCES users(id),
    accepted_at      TIMESTAMPTZ,
    rejected_at      TIMESTAMPTZ,
    rejection_reason TEXT,
    UNIQUE(emergency_id, team_id)
);

CREATE INDEX idx_eta_emergency ON emergency_team_assignments(emergency_id);
CREATE INDEX idx_eta_team ON emergency_team_assignments(team_id);
CREATE INDEX idx_eta_status ON emergency_team_assignments(status);

-- 2. Migrate existing single-team data into junction table
INSERT INTO emergency_team_assignments (
    emergency_id, team_id, status, assigned_by, assigned_at,
    accepted_by, accepted_at, rejected_at, rejection_reason
)
SELECT
    e.id,
    e.assigned_to_team,
    CASE
        WHEN e.team_accepted_at IS NOT NULL THEN 'accepted'
        WHEN e.team_rejected_at IS NOT NULL THEN 'rejected'
        ELSE 'pending'
    END,
    e.assigned_by_user,
    COALESCE(e.assigned_at, e.updated_at),
    e.team_accepted_by,
    e.team_accepted_at,
    e.team_rejected_at,
    e.team_rejection_reason
FROM emergencies e
WHERE e.assigned_to_team IS NOT NULL;

-- 3. Drop old single-team columns from emergencies
ALTER TABLE emergencies DROP COLUMN IF EXISTS assigned_to_team;
ALTER TABLE emergencies DROP COLUMN IF EXISTS team_accepted_by;
ALTER TABLE emergencies DROP COLUMN IF EXISTS team_accepted_at;
ALTER TABLE emergencies DROP COLUMN IF EXISTS team_rejected_at;
ALTER TABLE emergencies DROP COLUMN IF EXISTS team_rejection_reason;

-- Drop the old team index (renamed in migration 002)
DROP INDEX IF EXISTS idx_emergencies_assigned_team;
-- Drop the team_accepted_by index (renamed in migration 002)
DROP INDEX IF EXISTS idx_emergencies_team_accepted_by;
-- Drop the team_accepted_at index (created in migration 002)
DROP INDEX IF EXISTS idx_emergencies_team_accepted_at;

-- 4. Remove on_scene from valid statuses; convert existing on_scene to dispatched
UPDATE emergencies SET status = 'dispatched' WHERE status = 'on_scene';

ALTER TABLE emergencies DROP CONSTRAINT IF EXISTS emergencies_status_check;
ALTER TABLE emergencies ADD CONSTRAINT emergencies_status_check
    CHECK (status IN ('pending', 'accepted', 'assigned', 'dispatched', 'resolved', 'expired', 'cancelled'));
