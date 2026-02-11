-- SQL Script to clear all FCM device tokens from the database
-- Run this after wiping/recreating users to ensure fresh token registration

-- Option 1: Clear ALL device tokens (nuclear option)
UPDATE users SET device_token = NULL;

-- Option 2: Clear tokens for specific users by email
-- UPDATE users SET device_token = NULL WHERE email IN ('user1@example.com', 'user2@example.com');

-- Option 3: Clear tokens for users with specific roles
-- UPDATE users SET device_token = NULL WHERE role IN ('super_admin', 'admin_authority');

-- Verify which users still have tokens
SELECT id, email, display_name, role, device_token IS NOT NULL as has_token
FROM users 
WHERE device_token IS NOT NULL;
