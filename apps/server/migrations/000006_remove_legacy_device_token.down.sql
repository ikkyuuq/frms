-- =============================================================================
-- Migration: 000006_remove_legacy_device_token
-- Direction: DOWN
-- Description: Restores the device_token column to the users table.
--
-- Affects: users
--   - Adds: device_token (TEXT, nullable)
-- =============================================================================

ALTER TABLE users
ADD COLUMN IF NOT EXISTS device_token TEXT;
