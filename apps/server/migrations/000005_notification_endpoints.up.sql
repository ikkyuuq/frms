CREATE TABLE user_notification_endpoints (
    id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id           UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    token             TEXT NOT NULL,
    platform          VARCHAR(20) NOT NULL CHECK (platform IN ('web', 'android', 'ios')),
    installation_id   VARCHAR(255) NOT NULL,
    app_version       VARCHAR(64),
    status            VARCHAR(20) NOT NULL DEFAULT 'active'
                      CHECK (status IN ('active', 'invalid', 'revoked')),
    failure_count     INT NOT NULL DEFAULT 0,
    last_error        TEXT,
    last_seen_at      TIMESTAMPTZ,
    last_validated_at TIMESTAMPTZ,
    created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    UNIQUE(platform, installation_id)
);

CREATE INDEX idx_notification_endpoints_user_active
    ON user_notification_endpoints(user_id)
    WHERE status = 'active';

CREATE INDEX idx_notification_endpoints_token
    ON user_notification_endpoints(token);

CREATE INDEX idx_notification_endpoints_status
    ON user_notification_endpoints(status);
