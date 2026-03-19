-- SQL script to revoke all push notification endpoints
-- Run this after wiping/recreating users to ensure fresh endpoint registration

-- Option 1: Revoke ALL endpoints (nuclear option)
UPDATE user_notification_endpoints
SET status = 'revoked',
    revoked_at = NOW(),
    updated_at = NOW();

-- Option 2: Revoke endpoints for specific users by email
-- UPDATE user_notification_endpoints e
-- SET status = 'revoked', revoked_at = NOW(), updated_at = NOW()
-- FROM users u
-- WHERE e.user_id = u.id AND u.email IN ('user1@example.com', 'user2@example.com');

-- Option 3: Revoke endpoints for users with specific roles
-- UPDATE user_notification_endpoints e
-- SET status = 'revoked', revoked_at = NOW(), updated_at = NOW()
-- FROM users u
-- WHERE e.user_id = u.id AND u.role IN ('admin', 'responder_admin');

-- Verify which users still have active endpoints
SELECT u.id, u.email, u.display_name, u.role, COUNT(*) AS active_endpoints
FROM users u
JOIN user_notification_endpoints e ON e.user_id = u.id
WHERE e.status = 'active'
GROUP BY u.id, u.email, u.display_name, u.role
ORDER BY active_endpoints DESC;
