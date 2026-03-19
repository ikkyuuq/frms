-- =============================================================================
-- Migration: 000001_init
-- Direction: UP
-- Description: Initial schema creation for the Flood Risk Monitoring System.
--
-- Creates the complete core data model:
--   - users              : Application users with RBAC roles, notification prefs, PostGIS location
--   - authorities         : Command centers with geographic response radius
--   - teams               : Response units assigned to authorities
--   - team_members        : User-team membership with lead/member roles
--   - devices             : IoT sensors with PostGIS location and status
--   - device_readings     : Time-series telemetry (temperature, humidity, pressure, water level, rain)
--   - alerts              : Geospatial alerts with severity and source tracking
--   - notifications       : Per-user notification delivery log (FCM, email, SMS, web)
--   - emergencies         : Full emergency lifecycle (pending -> accepted -> assigned -> dispatched -> resolved)
--   - emergency_authority_assignments : Tracks authority assignment per emergency
--   - emergency_events    : Immutable audit log for emergency state transitions
--   - permissions         : RBAC reference table defining role/resource/action grants
--
-- Extensions enabled: pgcrypto, uuid-ossp, postgis
-- Indexes: GIST on all geometry columns, partial indexes on status/role/active flags
-- Seeded data: Default RBAC permissions for user, responder, responder_admin, admin roles
-- =============================================================================

CREATE EXTENSION IF NOT EXISTS "pgcrypto";
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "postgis";

-- -----------------------------------------------
-- 1. USERS
-- -----------------------------------------------
CREATE TABLE users (
    id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    firebase_uid     VARCHAR(255) UNIQUE,
    email            VARCHAR(255) UNIQUE,
    password_hash    TEXT,
    display_name     VARCHAR(255) NOT NULL,
    photo_url        TEXT,
    phone_number     VARCHAR(15),
    country_code     VARCHAR(3),
    provider         VARCHAR(50),
    verified         BOOLEAN NOT NULL DEFAULT FALSE,
    device_token     TEXT,

    -- RBAC: role system
    role             VARCHAR(50) NOT NULL DEFAULT 'user'
                     CHECK (role IN ('user', 'responder', 'responder_admin', 'admin')),
    is_active        BOOLEAN NOT NULL DEFAULT TRUE,

    -- Preferences
    location            GEOMETRY(POINT, 4326),
    notify_radius_km    DECIMAL(10,2) NOT NULL DEFAULT 10,
    min_alert_severity  VARCHAR(20) NOT NULL DEFAULT 'info',
    push_enabled        BOOLEAN NOT NULL DEFAULT TRUE,
    email_enabled       BOOLEAN NOT NULL DEFAULT FALSE,
    sms_enabled         BOOLEAN NOT NULL DEFAULT FALSE,

    last_login_at    TIMESTAMPTZ,
    created_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at       TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_users_firebase_uid ON users(firebase_uid);
CREATE INDEX idx_users_email ON users(email);
CREATE INDEX idx_users_role ON users(role) WHERE role IN ('responder', 'responder_admin', 'admin');
CREATE INDEX idx_users_active ON users(is_active) WHERE is_active = TRUE;
CREATE INDEX idx_users_location ON users USING GIST(location);

-- -----------------------------------------------
-- 2. AUTHORITIES (command centers with response radius)
-- Authority decides which teams respond to emergencies
-- -----------------------------------------------
CREATE TABLE authorities (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name                VARCHAR(255) NOT NULL,
    description         TEXT,
    admin_user_id       UUID REFERENCES users(id),
    center_latitude     DECIMAL(10, 8),
    center_longitude    DECIMAL(11, 8),
    response_radius_km  DECIMAL(10, 2) NOT NULL DEFAULT 50,
    contact_email       VARCHAR(255),
    contact_phone       VARCHAR(50),
    is_active           BOOLEAN NOT NULL DEFAULT TRUE,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_authorities_active ON authorities(is_active) WHERE is_active = TRUE;
CREATE INDEX idx_authorities_admin ON authorities(admin_user_id) WHERE admin_user_id IS NOT NULL;

-- -----------------------------------------------
-- 3. TEAMS (response units under authorities, no radius or location - authority assigns)
-- Authority has the location and radius, decides which team responds
-- -----------------------------------------------
CREATE TABLE teams (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    authority_id        UUID REFERENCES authorities(id) ON DELETE SET NULL,
    name                VARCHAR(255) NOT NULL,
    description         TEXT,
    contact_email       VARCHAR(255),
    contact_phone       VARCHAR(50),
    is_active           BOOLEAN NOT NULL DEFAULT TRUE,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_teams_active ON teams(is_active) WHERE is_active = TRUE;
CREATE INDEX idx_teams_authority ON teams(authority_id) WHERE authority_id IS NOT NULL;

-- -----------------------------------------------
-- 4. TEAM MEMBERS
-- -----------------------------------------------
CREATE TABLE team_members (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    team_id     UUID NOT NULL REFERENCES teams(id) ON DELETE CASCADE,
    user_id     UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    role        VARCHAR(50) NOT NULL DEFAULT 'member'
                CHECK (role IN ('member', 'lead')),
    is_active   BOOLEAN NOT NULL DEFAULT TRUE,
    joined_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    UNIQUE(team_id, user_id)
);

CREATE INDEX idx_team_members_user ON team_members(user_id) WHERE is_active = TRUE;
CREATE INDEX idx_team_members_team ON team_members(team_id) WHERE is_active = TRUE;

-- -----------------------------------------------
-- 5. DEVICES
-- -----------------------------------------------
CREATE TABLE devices (
    id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    device_id     VARCHAR(255) NOT NULL UNIQUE,
    location      GEOMETRY(POINT, 4326) NOT NULL,
    status        VARCHAR(50) NOT NULL DEFAULT 'active'
                  CHECK (status IN ('active', 'inactive', 'maintenance')),
    metadata      JSONB NOT NULL DEFAULT '{}',
    last_seen_at  TIMESTAMPTZ,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at    TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_devices_device_id ON devices(device_id);
CREATE INDEX idx_devices_location ON devices USING GIST(location);
CREATE INDEX idx_devices_status ON devices(status);

-- -----------------------------------------------
-- 6. DEVICE READINGS
-- -----------------------------------------------
CREATE TABLE device_readings (
    id              BIGSERIAL PRIMARY KEY,
    device_id       UUID NOT NULL REFERENCES devices(id) ON DELETE CASCADE,
    timestamp       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    temperature     DOUBLE PRECISION,
    humidity        DOUBLE PRECISION,
    pressure        DOUBLE PRECISION,
    water_level     DOUBLE PRECISION,
    rain_detected   BOOLEAN NOT NULL DEFAULT FALSE,
    raw_data        JSONB DEFAULT '{}',
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_device_readings_device ON device_readings(device_id, timestamp DESC);
CREATE INDEX idx_device_readings_timestamp ON device_readings(timestamp DESC);

-- -----------------------------------------------
-- 7. ALERTS
-- -----------------------------------------------
CREATE TABLE alerts (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    event       VARCHAR(50) NOT NULL,
    severity    VARCHAR(50) NOT NULL,
    source      UUID NOT NULL,
    source_type VARCHAR(20) NOT NULL DEFAULT 'device'
                CHECK (source_type IN ('device', 'user', 'system')),
    message     TEXT NOT NULL,
    location    GEOMETRY(POINT, 4326) NOT NULL,
    status      VARCHAR(50) NOT NULL DEFAULT 'pending',
    metadata    JSONB NOT NULL DEFAULT '{}',
    created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_alerts_source ON alerts(source);
CREATE INDEX idx_alerts_status ON alerts(status);
CREATE INDEX idx_alerts_event ON alerts(event);
CREATE INDEX idx_alerts_created_at ON alerts(created_at DESC);
CREATE INDEX idx_alerts_location ON alerts USING GIST(location);

-- -----------------------------------------------
-- 8. NOTIFICATIONS
-- -----------------------------------------------
CREATE TABLE notifications (
    id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id       UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    alert_id      UUID NOT NULL REFERENCES alerts(id) ON DELETE CASCADE,
    channel       VARCHAR(20) NOT NULL CHECK (channel IN ('fcm', 'email', 'sms', 'web')),
    status        VARCHAR(20) NOT NULL DEFAULT 'pending'
                  CHECK (status IN ('pending', 'sent', 'failed', 'delivered')),
    is_read       BOOLEAN NOT NULL DEFAULT FALSE,
    error_message TEXT,
    sent_at       TIMESTAMPTZ,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_notifications_user ON notifications(user_id, created_at DESC);
CREATE INDEX idx_notifications_alert_user ON notifications(alert_id, user_id);
CREATE INDEX idx_notifications_unread ON notifications(user_id) WHERE is_read = FALSE;

-- -----------------------------------------------
-- 9. EMERGENCIES (full lifecycle)
-- -----------------------------------------------
CREATE TABLE emergencies (
    id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    requester_id      UUID NOT NULL REFERENCES users(id),
    alert_id          UUID REFERENCES alerts(id) ON DELETE SET NULL,
    authority_id      UUID REFERENCES authorities(id) ON DELETE SET NULL,
    type              VARCHAR(50) NOT NULL CHECK (type IN (
                        'active_flood', 'normal_trapped', 'medical_support',
                        'evacuation', 'others')),
    priority          VARCHAR(20) NOT NULL DEFAULT 'high'
                      CHECK (priority IN ('low', 'medium', 'high', 'critical')),
    number_of_people  INT NOT NULL DEFAULT 1 CHECK (number_of_people > 0),
    location          GEOMETRY(POINT, 4326) NOT NULL,
    message           TEXT,
    status            VARCHAR(30) NOT NULL DEFAULT 'pending'
                      CHECK (status IN (
                        'pending', 'accepted', 'assigned', 'dispatched',
                        'en_route', 'on_scene', 'resolved', 'expired', 'cancelled')),

    -- Acceptance
    accepted_by_user  UUID REFERENCES users(id),
    accepted_by_team  UUID REFERENCES teams(id),
    accepted_at       TIMESTAMPTZ,

    -- Assignment (authority decides team assignment)
    assigned_to_user  UUID REFERENCES users(id),
    assigned_by_user  UUID REFERENCES users(id),
    assigned_at       TIMESTAMPTZ,

    -- Dispatch and resolution
    dispatched_at     TIMESTAMPTZ,
    resolved_at       TIMESTAMPTZ,
    resolution_notes  TEXT,

    created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    expires_at        TIMESTAMPTZ NOT NULL DEFAULT (NOW() + INTERVAL '30 minutes')
);

CREATE INDEX idx_emergencies_status ON emergencies(status) WHERE status IN ('pending', 'accepted', 'assigned', 'dispatched', 'en_route', 'on_scene');
CREATE INDEX idx_emergencies_requester ON emergencies(requester_id, created_at DESC);
CREATE INDEX idx_emergencies_authority ON emergencies(authority_id) WHERE authority_id IS NOT NULL;
CREATE INDEX idx_emergencies_assigned ON emergencies(assigned_to_user) WHERE assigned_to_user IS NOT NULL;
CREATE INDEX idx_emergencies_location ON emergencies USING GIST(location);
CREATE INDEX idx_emergencies_expires ON emergencies(expires_at) WHERE status = 'pending';
CREATE INDEX idx_emergencies_team ON emergencies(accepted_by_team) WHERE accepted_by_team IS NOT NULL;

-- -----------------------------------------------
-- 10. EMERGENCY AUTHORITY ASSIGNMENTS
-- Track which authority an emergency is assigned to
-- -----------------------------------------------
CREATE TABLE emergency_authority_assignments (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    emergency_id    UUID NOT NULL REFERENCES emergencies(id) ON DELETE CASCADE,
    authority_id    UUID NOT NULL REFERENCES authorities(id) ON DELETE CASCADE,
    assigned_by     UUID REFERENCES users(id),
    assigned_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    is_active       BOOLEAN NOT NULL DEFAULT TRUE,

    UNIQUE(emergency_id, authority_id)
);

CREATE INDEX idx_emergency_authority_eid ON emergency_authority_assignments(emergency_id) WHERE is_active = TRUE;
CREATE INDEX idx_emergency_authority_aid ON emergency_authority_assignments(authority_id) WHERE is_active = TRUE;

-- -----------------------------------------------
-- 11. EMERGENCY EVENTS (immutable audit log)
-- -----------------------------------------------
CREATE TABLE emergency_events (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    emergency_id    UUID NOT NULL REFERENCES emergencies(id) ON DELETE CASCADE,
    actor_id        UUID REFERENCES users(id),
    event_type      VARCHAR(50) NOT NULL,
    old_status      VARCHAR(30),
    new_status      VARCHAR(30),
    metadata        JSONB DEFAULT '{}',
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_emergency_events_eid ON emergency_events(emergency_id, created_at);

-- -----------------------------------------------
-- 12. PERMISSIONS (RBAC reference data)
-- -----------------------------------------------
CREATE TABLE permissions (
    role        VARCHAR(50) NOT NULL,
    resource    VARCHAR(100) NOT NULL,
    action      VARCHAR(50) NOT NULL,
    PRIMARY KEY(role, resource, action)
);

-- Permissions define what each role can do
-- Emergency Workflow:
--   1. User creates emergency (pending)
--   2. Admin authority accepts emergency for their authority (accepted)
--   3. Admin assigns emergency to specific team (assigned)
--   4. Team members respond to assigned emergencies (resolve, status updates)
--   5. Only admin can accept/assign - team members cannot self-select
INSERT INTO permissions (role, resource, action) VALUES
    -- Regular users can create and view emergencies
    ('user', 'emergency', 'create'),
    ('user', 'emergency', 'read'),
    ('user', 'alert', 'read'),
    ('user', 'device', 'read'),
    ('user', 'notification', 'read'),

    -- Team members (responder) can only respond to emergencies ASSIGNED by admin
    -- They CANNOT accept or self-select - admin controls all assignments
    ('responder', 'emergency', 'create'),
    ('responder', 'emergency', 'read'),
    -- REMOVED: ('responder', 'emergency', 'accept'), -- Only admin can accept
    ('responder', 'alert', 'read'),
    ('responder', 'device', 'read'),
    ('responder', 'notification', 'read'),

    -- Admin authority controls the entire emergency workflow
    ('responder_admin', 'emergency', 'create'),
    ('responder_admin', 'emergency', 'read'),
    ('responder_admin', 'emergency', 'accept'),    -- Accept for authority
    ('responder_admin', 'emergency', 'assign'),   -- Assign to specific team
    ('responder_admin', 'emergency', 'dispatch'), -- Mark as dispatched
    ('responder_admin', 'team', 'read'),
    ('responder_admin', 'team', 'update'),
    ('responder_admin', 'alert', 'read'),
    ('responder_admin', 'alert', 'create'),
    ('responder_admin', 'device', 'read'),
    ('responder_admin', 'notification', 'read'),
    ('responder_admin', 'user', 'read'),
    ('admin', 'emergency', 'create'),
    ('admin', 'emergency', 'read'),
    ('admin', 'emergency', 'accept'),
    ('admin', 'emergency', 'assign'),
    ('admin', 'emergency', 'dispatch'),
    ('admin', 'emergency', 'delete'),
    ('admin', 'team', 'create'),
    ('admin', 'team', 'read'),
    ('admin', 'team', 'update'),
    ('admin', 'team', 'delete'),
    ('admin', 'alert', 'read'),
    ('admin', 'alert', 'create'),
    ('admin', 'alert', 'update'),
    ('admin', 'device', 'read'),
    ('admin', 'device', 'create'),
    ('admin', 'device', 'update'),
    ('admin', 'notification', 'read'),
    ('admin', 'user', 'read'),
    ('admin', 'user', 'update'),
    ('admin', 'user', 'delete');
