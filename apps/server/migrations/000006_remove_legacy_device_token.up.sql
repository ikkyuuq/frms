-- =============================================================================
-- Migration: 000006_remove_legacy_device_token
-- Direction: UP
-- Description: Removes the legacy device_token column from the users table.
--
-- Affects: users
--   - Drops: device_token (TEXT)
--
-- The single-device token was superseded by the multi-endpoint
-- user_notification_endpoints table introduced in migration 000005.
-- =============================================================================

ALTER TABLE users
DROP COLUMN IF EXISTS device_token;
