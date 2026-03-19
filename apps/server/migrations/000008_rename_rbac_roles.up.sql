-- =============================================================================
-- Migration: 000008_rename_rbac_roles
-- Direction: UP
-- Description: First pass of RBAC role renaming for clearer naming conventions.
--
-- Affects: users, permissions
--   - Renames member_authority -> responder
--   - Renames admin_authority -> authority_admin
--   - Updates users.role CHECK constraint and partial index
--   - Updates all matching rows in both users and permissions tables
--
-- Intermediate step: final rename happens in migration 000009.
-- =============================================================================

ALTER TABLE users DROP CONSTRAINT IF EXISTS users_role_check;

UPDATE users
SET role = 'responder'
WHERE role = 'member_authority';

UPDATE users
SET role = 'authority_admin'
WHERE role = 'admin_authority';

UPDATE permissions
SET role = 'responder'
WHERE role = 'member_authority';

UPDATE permissions
SET role = 'authority_admin'
WHERE role = 'admin_authority';

ALTER TABLE users
ADD CONSTRAINT users_role_check
CHECK (role IN ('user', 'responder', 'authority_admin', 'super_admin'));

DROP INDEX IF EXISTS idx_users_role;

CREATE INDEX idx_users_role
ON users(role)
WHERE role IN ('responder', 'authority_admin', 'super_admin');
