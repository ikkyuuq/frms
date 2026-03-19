-- =============================================================================
-- Migration: 000008_rename_rbac_roles
-- Direction: DOWN
-- Description: Reverts first pass of RBAC role renaming.
--
-- Reverts: responder -> member_authority, authority_admin -> admin_authority
-- Restores original CHECK constraint and index on users.permissions.
-- =============================================================================

ALTER TABLE users DROP CONSTRAINT IF EXISTS users_role_check;

UPDATE users
SET role = 'member_authority'
WHERE role = 'responder';

UPDATE users
SET role = 'admin_authority'
WHERE role = 'authority_admin';

UPDATE permissions
SET role = 'member_authority'
WHERE role = 'responder';

UPDATE permissions
SET role = 'admin_authority'
WHERE role = 'authority_admin';

ALTER TABLE users
ADD CONSTRAINT users_role_check
CHECK (role IN ('user', 'member_authority', 'admin_authority', 'super_admin'));

DROP INDEX IF EXISTS idx_users_role;

CREATE INDEX idx_users_role
ON users(role)
WHERE role IN ('member_authority', 'admin_authority', 'super_admin');
