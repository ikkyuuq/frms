-- =============================================================================
-- Migration: 000009_rename_rbac_roles_final
-- Direction: UP
-- Description: Final RBAC role rename to production naming.
--
-- Affects: users, permissions
--   - Renames authority_admin -> responder_admin
--   - Renames super_admin -> admin
--   - Final role set: user, responder, responder_admin, admin
--   - Updates users.role CHECK constraint and partial index
-- =============================================================================

ALTER TABLE users DROP CONSTRAINT IF EXISTS users_role_check;

UPDATE users
SET role = 'responder_admin'
WHERE role = 'authority_admin';

UPDATE users
SET role = 'admin'
WHERE role = 'super_admin';

UPDATE permissions
SET role = 'responder_admin'
WHERE role = 'authority_admin';

UPDATE permissions
SET role = 'admin'
WHERE role = 'super_admin';

ALTER TABLE users
ADD CONSTRAINT users_role_check
CHECK (role IN ('user', 'responder', 'responder_admin', 'admin'));

DROP INDEX IF EXISTS idx_users_role;

CREATE INDEX idx_users_role
ON users(role)
WHERE role IN ('responder', 'responder_admin', 'admin');
