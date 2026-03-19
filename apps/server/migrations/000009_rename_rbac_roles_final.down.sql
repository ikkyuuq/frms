-- =============================================================================
-- Migration: 000009_rename_rbac_roles_final
-- Direction: DOWN
-- Description: Reverts final RBAC role rename.
--
-- Reverts: responder_admin -> authority_admin, admin -> super_admin
-- Restores intermediate role set and CHECK constraint.
-- =============================================================================

ALTER TABLE users DROP CONSTRAINT IF EXISTS users_role_check;

UPDATE users
SET role = 'authority_admin'
WHERE role = 'responder_admin';

UPDATE users
SET role = 'super_admin'
WHERE role = 'admin';

UPDATE permissions
SET role = 'authority_admin'
WHERE role = 'responder_admin';

UPDATE permissions
SET role = 'super_admin'
WHERE role = 'admin';

ALTER TABLE users
ADD CONSTRAINT users_role_check
CHECK (role IN ('user', 'responder', 'authority_admin', 'super_admin'));

DROP INDEX IF EXISTS idx_users_role;

CREATE INDEX idx_users_role
ON users(role)
WHERE role IN ('responder', 'authority_admin', 'super_admin');
