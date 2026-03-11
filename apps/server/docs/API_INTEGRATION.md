# FMS Server — Client Integration Guide

**Base URL:** `https://<host>/api/v1`
**Auth:** Firebase ID Token as `Authorization: Bearer <token>`

All responses follow:
```json
{ "success": true, "message": "...", "data": { ... } }
```
Errors: `{ "success": false, "message": "error reason" }`

---

## 1. Roles & Access

| Role | Level | Who | Can do |
|------|-------|-----|--------|
| `user` | 1 | Normal user (mobile) | Trigger/cancel emergencies, view nearby, manage own settings, view devices/alerts/weather |
| `responder` | 2 | Field responder (mobile) | + Accept emergencies, update status (on_scene), resolve, add notes |
| `responder_admin` | 3 | Team admin (web) | + Assign responders, dispatch, view dashboard, manage team members |
| `admin` | 4 | System admin (web) | + Create/delete teams, assign roles to any user |

---

## 2. Auth Flow

### Login / Register (all clients)
```
POST /auth/firebase
Body: { "id_token": "<firebase_id_token>" }
Response.data: User object (auto-creates user if first time)
```

After login, store the Firebase token and send it on every request:
```
Authorization: Bearer <firebase_id_token>
```

### Get Current User
```
GET /auth/me
Response.data: User object with role, preferences, etc.
```

### Register Notification Endpoint (mobile/web — for push notifications)
```
PUT /auth/device-token
Body: {
  "token": "<fcm_token>",
  "installation_id": "device-installation-id",
  "platform": "web|android|ios",
  "app_version": "1.0.0" // optional
}
```

### Revoke Notification Endpoint (on logout for current installation)
```
DELETE /auth/device-token
Body: {
  "installation_id": "device-installation-id",
  "platform": "web|android|ios"
}
```

---

## 3. Emergency Endpoints

### Trigger Emergency (mobile — any user)
```
POST /emergency/trigger
Body: {
  "type": "active_flood" | "normal_trapped" | "medical_support" | "evacuation" | "others",
  "number_of_people": 1,
  "message": "We are stuck on the roof",
  "location": { "latitude": 3.1234, "longitude": 101.6789 }
}
```
- One active emergency per user (30-min window). Returns error if already active.
- Creates alert + sends push notifications to nearby authorities.

### Get My Emergency (mobile — any user)
```
GET /emergency/mine
Response.data: Emergency object or 404
```

### Cancel My Emergency (mobile — any user)
```
POST /emergency/cancel
```
- Only works if status is `pending`.

### List Nearby Emergencies (all clients)
```
GET /emergency
Response.data: Emergency[]
```

### Get Emergency Detail (all clients)
```
GET /emergency/{emergency_id}
Response.data: Emergency with events[] (audit log)
```

### Accept Emergency (authority+)
```
POST /emergency/{emergency_id}/accept
Body: { "team_id": "optional-team-uuid" }  // body is optional
```
- Transitions: `pending` -> `accepted`

### Assign Responder (responder_admin+)
```
POST /emergency/{emergency_id}/assign
Body: { "assignee_id": "user-uuid" }
```
- Transitions: `accepted` -> `assigned`

### Dispatch (responder_admin+)
```
POST /emergency/{emergency_id}/dispatch
```
- Transitions: `accepted|assigned` -> `dispatched`

### Update Status (authority+)
```
POST /emergency/{emergency_id}/status
Body: { "status": "on_scene" }
```
- Only `on_scene` is accepted. Transitions: `dispatched` -> `on_scene`

### Resolve (authority+)
```
POST /emergency/{emergency_id}/resolve
Body: { "notes": "Evacuated 3 people safely" }  // optional
```
- Can resolve from any non-terminal state (`pending`, `accepted`, `assigned`, `dispatched`, `on_scene`).

### Add Note (authority+)
```
POST /emergency/{emergency_id}/notes
Body: { "note": "Approaching from north side" }
```

### Dashboard Stats (responder_admin+, web only)
```
GET /emergency/dashboard
Response.data: {
  "pending": 5, "accepted": 2, "assigned": 1, "dispatched": 3,
  "on_scene": 2, "resolved_today": 8, "expired_today": 1,
  "as_of": "2026-02-08T..."
}
```

### Emergency Status Flow
```
pending -> accepted -> assigned -> dispatched -> on_scene -> resolved
  |            |           |           |            |
  +--expired   +--cancel   +--cancel   +--cancel    +--cancel
  +--cancel                +--resolved +--resolved
                           (dispatch)
```
Note: `dispatched` can also transition directly to `resolved`. There is no `en_route` status.

---

## 4. Notifications

### Get My Notifications
```
GET /notifications
Response.data: NotificationWithAlert[] (includes embedded alert object)
```

### Get Unread Count
```
GET /notifications/unread-count
Response.data: { "unread_count": 5 }
```

### Mark All Read
```
PUT /notifications/mark-all-read
```

### Get Single Notification
```
GET /notifications/{id}
```

### Mark Single as Read
```
PUT /notifications/{id}/read
```

---

## 5. User Settings

### Get Preferences
```
GET /user/settings
Response.data: {
  "display_name": "...",
  "notifications": { "push_enabled": true, "email_enabled": false, "sms_enabled": false },
  "alert_severity": "warning",
  "notify_radius": 10.0
}
```

### Update Location (mobile — call on GPS change)
```
PUT /user/location
Body: { "latitude": 3.1234, "longitude": 101.6789 }
```

### Update Notify Radius
```
PUT /user/settings/notify-radius
Body: { "notify_radius": 10.0 }
```

### Update Notification Channels
```
PUT /user/settings/notifications
Body: { "push_enabled": true, "email_enabled": false, "sms_enabled": false }
```

### Update Alert Severity + Channels
```
PUT /user/settings/severity
Body: { "radius_km": 10.0, "alert_severity": "warning", "channels": ["push", "email"] }
```

---

## 6. Authorities (web — admin only)

### List Authorities
```
GET /authorities
Response.data: Authority[]
```

### Get Authority
```
GET /authorities/{id}
Response.data: Authority with teams[]
```

### Create Authority (admin only)
```
POST /authorities
Body: {
  "name": "Kuala Lumpur Authority",
  "description": "Main response authority for KL region",
  "admin_user_id": "uuid-of-admin",
  "center_latitude": 3.1390,
  "center_longitude": 101.6869,
  "response_radius_km": 50.0,
  "contact_email": "kl@fms.gov",
  "contact_phone": "+60123456789"
}
```
- `center_latitude` and `center_longitude` define the authority's base location.
- `response_radius_km` defines jurisdiction radius (default: 50km).
- `admin_user_id` assigns an responder_admin user to manage this authority.

### Update Authority (admin only)
```
PUT /authorities/{id}
Body: { "name": "New Name", "response_radius_km": 75.0, "is_active": true }
```
Partial update — only send changed fields. Updatable fields: `name`, `description`, `admin_user_id`, `center_latitude`, `center_longitude`, `response_radius_km`, `contact_email`, `contact_phone`, `is_active`.

### Delete Authority (admin only)
```
DELETE /authorities/{id}
```

### Find Teams in Range (for emergency routing)
```
GET /authorities/teams-in-range?lat=3.1390&lon=101.6869
Response.data: Team[]
```
Returns active teams whose authority covers the given location.

---

## 7. Teams (web — responder_admin+ / admin)

### List Teams (responder_admin+)
```
GET /teams
Response.data: Team[]
```

### Get Team (responder_admin+)
```
GET /teams/{id}
```

### Create Team (admin or responder_admin)
```
POST /teams
Body: {
  "name": "Kuala Lumpur Response Team",
  "description": "...",
  "authority_id": "uuid-of-authority",
  "contact_email": "kl@fms.gov",
  "contact_phone": "+60123456789"
}
```
- Teams have no location or radius - they are assigned by the authority.
- Super admin can specify any `authority_id` or create unassigned teams.
- Admin authority must create teams under their own authority (auto-assigned).

### Update Team (responder_admin+)
```
PUT /teams/{id}
Body: { "name": "New Name", "is_active": true, "contact_email": "new@email.com" }
```
Partial update — only send changed fields. Updatable fields: `name`, `description`, `contact_email`, `contact_phone`, `is_active`, `authority_id` (admin only).

### Delete Team (admin only)
```
DELETE /teams/{id}
```

### Get Team Members (responder_admin+)
```
GET /teams/{id}/members
Response.data: TeamMember[] (with nested user object)
```

### Add Member (responder_admin+)
```
POST /teams/{id}/members
Body: { "user_id": "uuid", "role": "member" | "lead" }
```
- `role` defaults to `"member" if omitted.
- Valid roles: `"member"` (can view assigned emergencies), `"lead"` (can resolve emergencies).

### Update Member Role (responder_admin+)
```
PUT /teams/{id}/members/{user_id}
Body: { "role": "lead" }
```

### Remove Member (responder_admin+)
```
DELETE /teams/{id}/members/{user_id}
```

### Get My Teams (any authenticated user)
```
GET /teams/mine
Response.data: Team[]
```

### Assign User Role (admin only)
```
PUT /users/{id}/role
Body: { "role": "responder" | "responder_admin" | "admin" | "user" }
```

---

## 8. Devices & Alerts (read-only, all authenticated)

### Devices
```
GET /devices                              → Device[]
GET /devices/{id}                         → Device
GET /devices/{device_id}/readings?limit=50 → DeviceReading[]
GET /devices/{device_id}/readings/latest   → DeviceReading
```
- `limit` query param: default `50`, max `1000`.

### Alerts
```
GET /alert/recent    → Alert[] (last 50)
GET /alert/{alert_id} → Alert
```

---

## 9. Weather & Map (all authenticated except tiles)

### Weather
```
GET /weather/{lat}/{lon}          → full weather (current + hourly + daily)
GET /weather/current/{lat}/{lon}  → current only
GET /weather/hourly/{lat}/{lon}   → hourly forecast
GET /weather/daily/{lat}/{lon}    → daily forecast
```

### Precipitation Tiles (PUBLIC — no auth)
```
GET /weather/tiles/precipitation/{z}/{x}/{y} → PNG image
```

### Satellite Thumbnail (PUBLIC — no auth)
```
GET /map/satellite/{lat}/{lng}?zoom=18&size=350 → PNG image
```
- `zoom`: 0–22, default `18`
- `size`: 50–1280, default `350`

---

## 10. Health Check (PUBLIC — no auth)

```
GET /health
Response: {
  "timestamp": "2026-02-08T...",
  "status": "ok",
  "version": "...",
  "environment": "...",
  "success": true
}
```

---

## 11. Real-time: Firebase RTDB

Emergency status is synced to Firebase Realtime Database at:
```
emergencies/{emergency_id}/info → Emergency object
```

**Flutter:** Listen with `FirebaseDatabase.instance.ref('emergencies/{id}/info').onValue`
**React:** Listen with `onValue(ref(db, 'emergencies/{id}/info'), snapshot => ...)`

Removed from RTDB when resolved/cancelled/expired.

---

## 12. Key Data Models (JSON shapes)

### User
```json
{
  "id": "uuid", "firebase_uid": "...", "email": "...",
  "country_code": "+60", "phone_number": "123456789",
  "display_name": "...", "photo_url": "...",
  "provider": "google|password|...",
  "verified": true,
  "role": "user",
  "is_active": true,
  "latitude": 3.12, "longitude": 101.67,
  "notify_radius_km": 10.0,
  "min_alert_severity": "warning",
  "push_enabled": true, "email_enabled": false, "sms_enabled": false,
  "last_login_at": "...",
  "created_at": "...", "updated_at": "..."
}
```
Note: `latitude`, `longitude`, `last_login_at`, `firebase_uid`, `photo_url`, `provider` may be omitted when null/empty.

### Emergency
```json
{
  "id": "uuid", "requester_id": "firebase_uid",
  "alert_id": "uuid-or-null",
  "type": "active_flood", "priority": "high",
  "number_of_people": 3, "message": "...",
  "location": { "latitude": 3.12, "longitude": 101.67 },
  "status": "pending",
  "accepted_by_user": null, "accepted_by_team": null, "accepted_at": null,
  "assigned_to_user": null, "assigned_by_user": null, "assigned_at": null,
  "dispatched_at": null, "resolved_at": null, "resolution_notes": null,
  "created_at": "...", "updated_at": "...", "expires_at": "...",
  "events": [
    {
      "id": "uuid", "emergency_id": "uuid",
      "actor_id": "user-uuid-or-null",
      "event_type": "created",
      "old_status": null, "new_status": "pending",
      "metadata": {},
      "created_at": "..."
    }
  ]
}
```
Note: Nullable fields (`alert_id`, `accepted_by_*`, `assigned_*`, `dispatched_at`, `resolved_at`, `resolution_notes`) are omitted when null.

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
  "created_at": "...",
  "updated_at": "..."
}
```
Note: 
- Teams have no location or radius - the authority decides assignments.
- `authority_id`, `description`, `contact_email`, `contact_phone` may be omitted when null.

### Authority
```json
{
  "id": "uuid",
  "name": "Kuala Lumpur Authority",
  "description": "Main response authority for KL region",
  "admin_user_id": "uuid",
  "center_latitude": 3.1390,
  "center_longitude": 101.6869,
  "response_radius_km": 50.0,
  "contact_email": "kl@fms.gov",
  "contact_phone": "+60123456789",
  "is_active": true,
  "created_at": "...",
  "updated_at": "..."
}
```
Note:
- Authority has `center_latitude`, `center_longitude` for its base location.
- `response_radius_km` defines the jurisdiction radius (default: 50km).
- All teams under this authority can be assigned to emergencies within this radius.

### TeamMember
```json
{
  "id": "uuid", "team_id": "uuid", "user_id": "uuid",
  "role": "member|lead",
  "is_active": true, "joined_at": "...",
  "user": { ...User }
}
```

### Device
```json
{
  "id": "uuid", "device_id": "hardware-device-id",
  "location": { "latitude": 3.12, "longitude": 101.67 },
  "status": "active|inactive|maintenance",
  "metadata": {
    "water_level_threshold": 2.5,
    "rain_detection_enabled": true,
    "notify_radius": 10.0
  },
  "created_at": "...", "updated_at": "...",
  "last_seen_at": "..."
}
```

### DeviceReading
```json
{
  "id": 1, "device_id": "hardware-device-id",
  "timestamp": "...",
  "temperature": 30.5, "humidity": 85.0, "pressure": 1013.2,
  "water_level": 1.5,
  "water_flow_rate": 0.3,
  "rain_detected": true,
  "rain_intensity": 5.2,
  "rain_accumulation": 12.0,
  "raw_data": {},
  "alert_severity": "warning",
  "created_at": "..."
}
```
Note: `water_flow_rate`, `rain_intensity`, `rain_accumulation`, `raw_data`, `alert_severity` may be omitted when null.

### Alert
```json
{
  "id": "uuid", "event": "flood|rain|emergency",
  "severity": "info|warning|danger|critical",
  "source": "device-id-or-user-id", "status": "pending|active|resolved|dismissed",
  "message": "...", "location": { "latitude": 3.12, "longitude": 101.67 },
  "metadata": {}, "created_at": "...", "updated_at": "..."
}
```

### Notification (with alert)
```json
{
  "id": "uuid", "user_id": "uuid", "alert_id": "uuid",
  "channel": "fcm|email|sms|web", "status": "pending|sent|failed|delivered",
  "is_read": false, "sent_at": "...",
  "error_message": "...",
  "created_at": "...",
  "alert": { ...Alert }
}
```
Note: `error_message` and `sent_at` may be omitted when null/empty.

---

## 13. Client-Specific Notes

### Flutter Mobile (normal user)
- Login with Firebase Auth -> call `POST /auth/firebase` -> store user
- Register FCM token on startup -> `PUT /auth/device-token`
- Update GPS location periodically -> `PUT /user/location`
- Emergency: trigger -> poll `GET /emergency/mine` or listen RTDB
- Notifications: fetch `GET /notifications`, poll unread count
- Weather: fetch on map view, and dashboard

### Flutter Mobile (team member / responder)
- Same as normal user, plus:
- `GET /teams/mine` to see assigned teams
- Accept emergencies from push notification -> `POST /emergency/{id}/accept`
- Update status as you respond -> `POST /emergency/{id}/status` with `on_scene`
- Resolve when done -> `POST /emergency/{id}/resolve`
- Add notes during response -> `POST /emergency/{id}/notes`

### Vite+React Web (normal user)
- Same authenticated endpoints as mobile, plus:
- Map view(from mapbox) same as mobile, plus roles visibility
- Weather Dashboard view same as mobile
- Inbox view
- Real-time updates via Firebase RTDB listener on active emergencies

### Vite+React Web (responder)
- Same as normal user, plus:
- Authority Dashboard view: `GET /emergency/dashboard` for stats
- Real-time updates via Firebase RTDB listener on active emergencies

### Vite+React Web (responder_admin)
- Same as normal user and responder, plus:
- Emergency list: `GET /emergency` -> click to see detail with event log
- Accept/assign/dispatch workflow from emergency detail
- Team management: CRUD teams, manage members
- Real-time updates via Firebase RTDB listener on active emergencies

### Vite+React Web (admin)
- Everything normal user, responder, and responder admin can do, plus:
- `POST /teams` to create new teams
- `DELETE /teams/{id}` to remove teams
- `PUT /users/{id}/role` to promote/demote users

---

## 14. Error Codes

| HTTP | Meaning |
|------|---------|
| 400 | Bad request (validation failed, invalid state transition) |
| 401 | Missing or invalid Firebase token |
| 403 | Insufficient role / account deactivated |
| 404 | Resource not found |
| 500 | Server error |
