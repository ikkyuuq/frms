# FMS Server - Client Integration Guide

**Base URL:** `https://<host>/api/v1`
**Auth:** Firebase ID token as `Authorization: Bearer <token>`

Most endpoints return the standard JSON envelope:

```json
{ "success": true, "message": "...", "data": { ... } }
```

Error format:

```json
{ "success": false, "message": "error reason" }
```

Exceptions:
- `GET /health` returns a direct JSON object (no `message`/`data` wrapper)
- `GET /weather/tiles/precipitation/{z}/{x}/{y}` and `GET /map/satellite/{lat}/{lng}` return PNG binary

---

## 1. Architecture and Roles (Current)

### 1.1 Core Architecture

- Authorities own jurisdiction (`center_latitude`, `center_longitude`, `response_radius_km`)
- Teams belong to an authority (teams do not have their own radius/location)
- Emergencies are accepted by an authority admin, then assigned to one or more teams
- Team leads accept/reject assignments; first accepted team dispatches the emergency

### 1.2 Role Hierarchy

| Role | Level | Typical client | Can do |
|------|-------|----------------|--------|
| `user` | 1 | Mobile/Web citizen | Trigger/cancel own emergency, view feeds, manage own settings |
| `responder` | 2 | Field responder | View team-assigned emergencies; team leads can accept/reject/update/resolve |
| `responder_admin` | 3 | Authority admin | Accept emergency for authority, assign teams, manage teams/members, view dashboard |
| `admin` | 4 | Platform admin | Full access + authority CRUD + assign/remove authority admins + assign user roles |

---

## 2. Authentication and Session Endpoints

### Login / Register

```http
POST /auth/firebase
```

Body:

```json
{ "id_token": "<firebase_id_token>" }
```

Returns `User` in `data` (creates backend user on first login).

### Get Current User

```http
GET /auth/me
```

Returns authenticated `User` in `data`.

### Register Push Endpoint

```http
PUT /auth/device-token
```

Body:

```json
{
  "token": "<fcm_token>",
  "installation_id": "device-installation-id",
  "platform": "web|android|ios",
  "app_version": "1.0.0"
}
```

### Revoke Push Endpoint (Logout)

```http
DELETE /auth/device-token
```

Body:

```json
{
  "installation_id": "device-installation-id",
  "platform": "web|android|ios"
}
```

---

## 3. Emergency Domain (New Workflow)

### 3.1 Lifecycle

```text
pending -> accepted -> assigned -> dispatched -> resolved
   |          |           |            |
   +-> expired|           +-> cancelled +-> cancelled
   +-> cancelled

Extra operation:
accepted -> pending via /emergency/{id}/cancel-acceptance
```

Notes:
- `on_scene` is removed
- Team assignments are many-to-one (`emergency_team_assignments`)
- First team acceptance triggers `assigned -> dispatched`
- User cancel while `pending` permanently deletes the emergency record

### 3.2 Any Authenticated User

#### Trigger Emergency

```http
POST /emergency/trigger
```

Body:

```json
{
  "type": "active_flood|normal_trapped|medical_support|evacuation|others",
  "number_of_people": 1,
  "message": "We are stuck on the roof",
  "location": { "latitude": 3.1234, "longitude": 101.6789 }
}
```

Rules:
- One active emergency per requester
- Active window enforced by server logic

#### Get My Active Emergency

```http
GET /emergency/mine
```

Returns `Emergency` or 404 if none.

#### Cancel My Pending Emergency

```http
POST /emergency/cancel
```

Only works on `pending`. Current behavior is hard delete.

#### List Emergencies Visible to Me

```http
GET /emergency
```

Visibility rules:
- `admin`: all
- `responder_admin`: pending + emergencies under their authority
- `responder`: emergencies assigned to their teams
- `user`: feed from server default visibility

#### Get Emergency Detail

```http
GET /emergency/{emergency_id}
```

Returns emergency with `events[]` and `team_assignments[]`.

### 3.3 Responder Admin / Admin (Authority Control)

#### Accept Emergency for Authority

```http
POST /emergency/{emergency_id}/accept
```

Body:

```json
{ "authority_id": "authority-uuid" }
```

Rules:
- Emergency must be `pending`
- Caller must manage that authority

#### Cancel Authority Acceptance

```http
POST /emergency/{emergency_id}/cancel-acceptance
```

Transitions `accepted -> pending` and clears authority ownership.

#### Assign Team (Multi-team Supported)

```http
POST /emergency/{emergency_id}/assign
```

Body:

```json
{ "team_id": "team-uuid" }
```

Rules:
- Valid source states: `accepted`, `assigned`, `dispatched`
- First assignment sets `accepted -> assigned`
- Additional assignments append to `team_assignments[]`

#### Dashboard Stats

```http
GET /emergency/dashboard
```

Response data shape:

```json
{
  "pending": 5,
  "accepted": 2,
  "assigned": 1,
  "dispatched": 3,
  "resolved_today": 8,
  "expired_today": 1,
  "as_of": "2026-03-17T..."
}
```

### 3.4 Authority Team Actions (Responder+)

These require authority role and team lead permissions for the target team/emergency.

#### Team Accept Assignment

```http
POST /emergency/{emergency_id}/team-accept
```

Body:

```json
{ "team_id": "team-uuid" }
```

#### Team Reject Assignment

```http
POST /emergency/{emergency_id}/team-reject
```

Body:

```json
{ "team_id": "team-uuid", "reason": "Not enough equipment" }
```

#### Update Emergency Status

```http
POST /emergency/{emergency_id}/status
```

Body:

```json
{ "status": "assigned|dispatched|resolved|cancelled|..." }
```

Transitions are validated server-side.

#### Resolve Emergency

```http
POST /emergency/{emergency_id}/resolve
```

Body (optional):

```json
{ "notes": "Evacuated 3 people safely" }
```

#### Add Note

```http
POST /emergency/{emergency_id}/notes
```

Body:

```json
{ "note": "Approaching from north side" }
```

---

## 4. Notifications

```http
GET /notifications
GET /notifications/unread-count
PUT /notifications/mark-all-read
GET /notifications/{id}
PUT /notifications/{id}/read
```

`GET /notifications/unread-count` returns:

```json
{ "unread_count": 5 }
```

---

## 5. User Settings

### Get Preferences

```http
GET /user/settings
```

Response data shape:

```json
{
  "user_id": "uuid",
  "display_name": "...",
  "email": "...",
  "email_verified": true,
  "notifications": {
    "push_enabled": true,
    "email_enabled": false
  },
  "alert_severity": "danger",
  "notify_radius": 10
}
```

### Update Location

```http
PUT /user/location
```

Body:

```json
{ "latitude": 3.1234, "longitude": 101.6789 }
```

### Update Notify Radius

```http
PUT /user/settings/notify-radius
```

Body:

```json
{ "notify_radius": 10.0 }
```

### Update Notification Channels

```http
PUT /user/settings/notifications
```

Body:

```json
{ "push_enabled": true, "email_enabled": false }
```

### Update Combined Preferences

```http
PUT /user/settings/severity
```

Body:

```json
{
  "radius_km": 10.0,
  "alert_severity": "danger",
  "channels": ["push", "email"]
}
```

---

## 6. Authorities

### Admin Only

```http
POST /authorities
GET /authorities
GET /authorities/{id}
PUT /authorities/{id}
DELETE /authorities/{id}
POST /authorities/{id}/assign-admin
DELETE /authorities/{id}/admin
```

Create body:

```json
{
  "name": "Kuala Lumpur Authority",
  "description": "Main response authority for KL region",
  "admin_user_id": "uuid-of-admin",
  "center_latitude": 3.139,
  "center_longitude": 101.6869,
  "response_radius_km": 50,
  "contact_email": "kl@fms.gov",
  "contact_phone": "+60123456789"
}
```

### Responder Admin / Admin

```http
GET /authorities/mine
```

Returns authority managed by current responder admin.

---

## 7. Teams

### Team CRUD (Responder Admin / Admin)

```http
GET /teams
POST /teams
GET /teams/{id}
PUT /teams/{id}
DELETE /teams/{id}
```

Create body:

```json
{
  "name": "Kuala Lumpur Response Team",
  "description": "...",
  "contact_email": "kl@fms.gov",
  "contact_phone": "+60123456789",
  "authority_id": "optional-for-admin"
}
```

Notes:
- `admin` may set `authority_id` or create unassigned teams
- `responder_admin` is auto-scoped to their authority

### Team Members (Responder Admin / Admin)

```http
GET /teams/{id}/members
POST /teams/{id}/members
PUT /teams/{id}/members/{user_id}
DELETE /teams/{id}/members/{user_id}
```

Add member body:

```json
{ "user_id": "uuid", "role": "member|lead" }
```

### My Teams (Any Authenticated User)

```http
GET /teams/mine
```

### Assign Platform Role (Admin)

```http
PUT /users/{id}/role
```

Body:

```json
{ "role": "user|responder|responder_admin|admin" }
```

---

## 8. Devices and Alerts (Read-only)

### Devices

```http
GET /devices
GET /devices/{id}
GET /devices/{device_id}/readings?limit=50
GET /devices/{device_id}/readings/latest
```

`limit` default `50`, max `1000`.

### Alerts

```http
GET /alert/recent
GET /alert/{alert_id}
```

---

## 9. Weather and Map

### Weather (Authenticated)

```http
GET /weather/{lat}/{lon}
GET /weather/current/{lat}/{lon}
GET /weather/hourly/{lat}/{lon}
GET /weather/daily/{lat}/{lon}
```

### Public Map/Tile Endpoints

```http
GET /weather/tiles/precipitation/{z}/{x}/{y}
GET /map/satellite/{lat}/{lng}?zoom=18&size=350
```

Satellite params:
- `zoom`: `0..22` (default `18`)
- `size`: `50..1280` (default `350`)

---

## 10. Health (Public)

```http
GET /health
```

Returns:

```json
{
  "timestamp": "2026-03-17T...",
  "status": "ok",
  "version": "...",
  "environment": "...",
  "success": true
}
```

---

## 11. Real-time Sync (Firebase RTDB)

Active emergencies are synced to:

```text
emergencies/{emergency_id}/info
```

Entry is removed when emergency is resolved/expired/deleted.

Examples:
- Flutter: `FirebaseDatabase.instance.ref('emergencies/{id}/info').onValue`
- React: `onValue(ref(db, 'emergencies/{id}/info'), callback)`

---

## 12. Key Data Models (Current)

### User

```json
{
  "id": "uuid",
  "firebase_uid": "...",
  "email": "...",
  "country_code": "+60",
  "phone_number": "123456789",
  "display_name": "...",
  "photo_url": "...",
  "provider": "google|password|phone|firebase",
  "verified": true,
  "role": "user|responder|responder_admin|admin",
  "is_active": true,
  "latitude": 3.12,
  "longitude": 101.67,
  "notify_radius_km": 10,
  "min_alert_severity": "danger",
  "push_enabled": true,
  "email_enabled": false,
  "sms_enabled": false,
  "last_login_at": "...",
  "created_at": "...",
  "updated_at": "..."
}
```

### Emergency

```json
{
  "id": "uuid",
  "requester_id": "user-uuid",
  "requester_name": "optional",
  "requester_phone": "optional",
  "requester_country_code": "optional",
  "alert_id": "uuid",
  "type": "active_flood|normal_trapped|medical_support|evacuation|others",
  "priority": "low|medium|high|critical",
  "number_of_people": 3,
  "location": { "latitude": 3.12, "longitude": 101.67 },
  "message": "...",
  "status": "pending|accepted|assigned|dispatched|resolved|expired|cancelled",
  "authority_id": "uuid",
  "authority_name": "Authority name",
  "accepted_by_user": "uuid",
  "accepted_at": "...",
  "assigned_by_user": "uuid",
  "assigned_at": "...",
  "dispatched_at": "...",
  "resolved_at": "...",
  "resolution_notes": "...",
  "created_at": "...",
  "updated_at": "...",
  "expires_at": "...",
  "team_assignments": [
    {
      "id": "uuid",
      "emergency_id": "uuid",
      "team_id": "uuid",
      "team_name": "Rescue Alpha",
      "status": "pending|accepted|rejected",
      "assigned_by": "uuid",
      "assigned_at": "...",
      "accepted_by": "uuid",
      "accepted_at": "...",
      "rejected_at": "...",
      "rejection_reason": "..."
    }
  ],
  "events": [
    {
      "id": "uuid",
      "emergency_id": "uuid",
      "actor_id": "uuid",
      "event_type": "created|accepted_for_authority|team_assigned|team_accepted|team_rejected|resolved|...",
      "old_status": "pending",
      "new_status": "accepted",
      "metadata": {},
      "created_at": "..."
    }
  ]
}
```

### Team

```json
{
  "id": "uuid",
  "authority_id": "uuid",
  "name": "...",
  "description": "...",
  "contact_email": "...",
  "contact_phone": "...",
  "is_active": true,
  "member_count": 12,
  "my_role": "member|lead",
  "created_at": "...",
  "updated_at": "..."
}
```

### TeamMember

```json
{
  "id": "uuid",
  "team_id": "uuid",
  "user_id": "uuid",
  "role": "member|lead",
  "is_active": true,
  "joined_at": "...",
  "user": {
    "id": "uuid",
    "display_name": "...",
    "email": "...",
    "role": "responder"
  }
}
```

### Authority

```json
{
  "id": "uuid",
  "name": "Kuala Lumpur Authority",
  "description": "Main response authority for KL region",
  "admin_user_id": "uuid",
  "center_latitude": 3.139,
  "center_longitude": 101.6869,
  "response_radius_km": 50,
  "contact_email": "kl@fms.gov",
  "contact_phone": "+60123456789",
  "is_active": true,
  "team_count": 4,
  "created_at": "...",
  "updated_at": "..."
}
```

### Device

```json
{
  "id": "uuid",
  "device_id": "hardware-device-id",
  "location": { "latitude": 3.12, "longitude": 101.67 },
  "status": "active|inactive|maintenance",
  "threshold": {
    "danger": 1.5,
    "info": 3.0,
    "safe": 4.0
  },
  "metadata": {
    "rain_detection_enabled": true,
    "notify_radius": 10
  },
  "created_at": "...",
  "updated_at": "...",
  "last_seen_at": "..."
}
```

### DeviceReading

```json
{
  "id": 1,
  "device_id": "hardware-device-id",
  "timestamp": "...",
  "temperature_bme": 30.5,
  "humidity_bme": 85,
  "temperature_dht": 30.1,
  "humidity_dht": 84.6,
  "pressure": 1013.2,
  "water_surface_distance": 1.5,
  "rain_detected": true,
  "raw_data": {},
  "created_at": "..."
}
```

Note: `air_quality` is optional and omitted when unavailable.

### Alert

```json
{
  "id": "uuid",
  "event": "flood|rain|emergency",
  "severity": "info|danger|critical",
  "source": "device-or-user-or-system-id",
  "source_type": "device|user|system",
  "status": "pending|active|resolved|dismissed",
  "message": "...",
  "location": { "latitude": 3.12, "longitude": 101.67 },
  "metadata": {},
  "created_at": "...",
  "updated_at": "..."
}
```

### Notification (with alert)

```json
{
  "id": "uuid",
  "user_id": "uuid",
  "alert_id": "uuid",
  "channel": "fcm|email|sms|web",
  "status": "pending|sent|failed|delivered",
  "is_read": false,
  "sent_at": "...",
  "error_message": "...",
  "created_at": "...",
  "alert": { "id": "...", "event": "...", "severity": "..." }
}
```

### NotificationEndpoint

```json
{
  "id": "uuid",
  "user_id": "uuid",
  "token": "...",
  "platform": "web|android|ios",
  "installation_id": "...",
  "app_version": "1.0.0",
  "status": "active|invalid|revoked",
  "failure_count": 0,
  "last_error": "...",
  "last_seen_at": "...",
  "last_validated_at": "...",
  "created_at": "...",
  "updated_at": "..."
}
```

---

## 13. Client Integration Notes

### Mobile User Flow
- Firebase login -> `POST /auth/firebase`
- Register FCM endpoint on startup -> `PUT /auth/device-token`
- Update GPS periodically -> `PUT /user/location`
- Trigger/cancel emergency -> `POST /emergency/trigger`, `POST /emergency/cancel`
- Follow active emergency via `GET /emergency/mine` + RTDB listener

### Responder / Team Lead Flow
- Load assigned teams -> `GET /teams/mine`
- View assigned emergencies -> `GET /emergency`
- Act as lead -> `POST /emergency/{id}/team-accept` or `/team-reject`
- Update/resolve -> `POST /emergency/{id}/status`, `/resolve`, `/notes`

### Responder Admin Flow
- See authority -> `GET /authorities/mine`
- Accept for authority -> `POST /emergency/{id}/accept`
- Assign one or many teams -> `POST /emergency/{id}/assign`
- Release ownership if needed -> `POST /emergency/{id}/cancel-acceptance`
- Team operations -> `/teams` and `/teams/{id}/members`

### Admin Flow
- Manage authorities -> `/authorities` + assign/remove authority admin
- Manage global role assignment -> `PUT /users/{id}/role`

---

## 14. Common Error Codes

| HTTP | Meaning |
|------|---------|
| 400 | Validation error or invalid state transition |
| 401 | Missing/invalid Firebase token |
| 403 | Role restriction or ownership violation |
| 404 | Resource not found |
| 500 | Internal server error |
