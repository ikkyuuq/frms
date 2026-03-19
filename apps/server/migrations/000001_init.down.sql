-- =============================================================================
-- Migration: 000001_init
-- Direction: DOWN
-- Description: Drops all core tables and extensions created in the initial migration.
--
-- Tables dropped (in dependency order): permissions, emergency_events,
--   emergency_authority_assignments, emergencies, notifications, alerts,
--   device_readings, devices, team_members, teams, authorities, users
-- Extensions removed: postgis, uuid-ossp
-- =============================================================================

DROP TABLE IF EXISTS permissions;
DROP TABLE IF EXISTS emergency_events;
DROP TABLE IF EXISTS emergency_authority_assignments;
DROP TABLE IF EXISTS emergencies;
DROP TABLE IF EXISTS notifications;
DROP TABLE IF EXISTS alerts;
DROP TABLE IF EXISTS device_readings;
DROP TABLE IF EXISTS devices;
DROP TABLE IF EXISTS team_members;
DROP TABLE IF EXISTS teams;
DROP TABLE IF EXISTS authorities;
DROP TABLE IF EXISTS users;

DROP EXTENSION IF EXISTS postgis;
DROP EXTENSION IF EXISTS "uuid-ossp";
