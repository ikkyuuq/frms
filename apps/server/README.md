# FMS Server - Flood Management System Backend

A Go-based REST API server for the Flood Management System (FMS). Handles emergencies, team coordination, device monitoring, alerts, and real-time notifications via Firebase.

## Overview

FMS Server provides:
- **Emergency Management**: Trigger, accept, assign, dispatch, and resolve flood emergencies
- **Team Coordination**: Authority-based team management with role-based access control
- **Real-time Notifications**: Push notifications via Firebase Cloud Messaging (FCM)
- **Device Monitoring**: IoT sensor data ingestion and flood detection
- **Weather Integration**: Current conditions and forecasts via OpenWeatherMap
- **Map Integration**: Satellite imagery and precipitation tiles via Mapbox

## Architecture

```
┌─────────────────┐     ┌──────────────┐     ┌─────────────────┐
│   Mobile App    │     │   Web App    │     │   IoT Devices   │
│   (Flutter)     │     │  (React)     │     │   (Sensors)     │
└────────┬────────┘     └──────┬───────┘     └────────┬────────┘
         │                      │                      │
         └──────────────────────┼──────────────────────┘
                                │
                    ┌───────────▼───────────┐
                    │    FMS Server API     │
                    │   (This Repository)   │
                    └───────────┬───────────┘
                                │
            ┌───────────────────┼───────────────────┐
            │                   │                   │
     ┌──────▼──────┐    ┌───────▼────────┐  ┌──────▼──────┐
     │ PostgreSQL  │    │  Firebase RTDB │  │    MQTT     │
     │ + PostGIS   │    │  (Real-time)   │  │  (Sensors)  │
     └─────────────┘    └────────────────┘  └─────────────┘
```

**Key Design Decision**: 
- **Authorities** have `center_latitude`, `center_longitude`, and `response_radius_km` - they define the coverage area
- **Teams** are simple response units under an authority - they have no location or radius
- The **authority** decides which team responds to which emergency request

## Prerequisites

### Required Software
- **Go** 1.23+
- **Docker** & **Docker Compose** (for PostgreSQL/PostGIS database)
- **Cloudflare** account (for tunneling local development server)

### Required Services
1. **Firebase Project** (for authentication and real-time database)
   - Enable Authentication (Google, Email/Password providers)
   - Enable Realtime Database
   - Download service account key JSON

2. **OpenWeatherMap API Key** (for weather data)
   - Sign up at https://openweathermap.org/api

3. **Mapbox Access Token** (for maps and satellite imagery)
   - Sign up at https://mapbox.com

4. **SendGrid Account** (optional, for email notifications)
   - Sign up at https://sendgrid.com

5. **Cloudflare Tunnel** (for mobile/web app access)
   - Used to expose local server to the internet with HTTPS

## Quick Start

### 1. Clone and Setup

```bash
# Clone the repository
git clone <repository-url>
cd fms-server

# Install Go dependencies
go mod download

# Install tools (golang-migrate, air for live reload)
go install -tags 'postgres' github.com/golang-migrate/migrate/v4/cmd/migrate@latest
go install github.com/air-verse/air@latest
```

### 2. Configure Environment

Copy `.env.example` to `.env` and fill in your credentials:

```bash
cp .env.example .env
```

Edit `.env` with your values:

```env
# Server
SERVER_HOST=0.0.0.0
SERVER_PORT=8080

# Database (Docker will create this)
DATABASE_URL=postgres://fms_user:password@localhost:5432/fms?sslmode=disable

# JWT (generate a secure secret)
JWT_SECRET=your-super-secret-key-change-in-production
JWT_ACCESS_TOKEN_EXPIRY=15
JWT_REFRESH_TOKEN_EXPIRY=7

# Weather API
MAPBOX_ACCESS_TOKEN=pk.your_mapbox_token_here
OPENWEATHERMAP_API_KEY=your_openweather_api_key_here
WEATHER_CACHE_TTL=5

# Firebase
FCM_CREDENTIALS_PATH=/absolute/path/to/firebase-adminsdk.json
FCM_PROJECT_ID=your-firebase-project-id
FIREBASE_DATABASE_URL=https://your-project-default-rtdb.asia-southeast1.firebasedatabase.app

# SendGrid (optional)
SENDGRID_API_KEY=SG.your_sendgrid_key_here
EMAIL_FROM_ADDRESS=alerts@yourdomain.com
EMAIL_FROM_NAME=FMS Alert System

# MQTT (for IoT devices)
MQTT_BROKER_URL=tcp://your-mqtt-broker:1883
MQTT_CLIENT_ID=fms-backend
MQTT_TOPIC=sensors/+/+
MQTT_USERNAME=your_mqtt_username
MQTT_PASSWORD=your_mqtt_password

# Logging
LOG_LEVEL=debug
LOG_FORMAT=json

# Application
APP_ENV=development
APP_VERSION=1.0.0
```

### 3. Start Database

```bash
# Start PostgreSQL with PostGIS in Docker
make db-start

# Or manually:
docker-compose up -d
```

The database will be available at `localhost:5432` with:
- Database: `fms`
- User: `fms_user`
- Password: `password`

### 4. Run Database Migrations

```bash
# Run migrations to create all tables
make migrate-up

# Or manually:
migrate -path ./migrations -database "postgres://fms_user:password@localhost:5432/fms?sslmode=disable" up
```

**Migration Status Commands:**
```bash
# Check current version
migrate -path ./migrations -database "postgres://fms_user:password@localhost:5432/fms?sslmode=disable" version

# Rollback last migration
make migrate-down

# Reset all migrations (drops everything)
migrate -path ./migrations -database "postgres://fms_user:password@localhost:5432/fms?sslmode=disable" drop -f
```

### 5. Setup Cloudflare Tunnel (Required for Mobile/Web Apps)

Since mobile apps and web apps need HTTPS and a public URL, use Cloudflare Tunnel to expose your local server:

#### Install cloudflared
```bash
# macOS
brew install cloudflared

# Linux
curl -L --output cloudflared.deb https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64.deb
sudo dpkg -i cloudflared.deb

# Or download from: https://github.com/cloudflare/cloudflared/releases
```

#### Authenticate with Cloudflare
```bash
cloudflared tunnel login
```
This will open a browser to authenticate. Select your domain.

#### Create a Tunnel
```bash
# Create a named tunnel
cloudflared tunnel create fms-dev

# This outputs a tunnel ID like: 12345abc-def6-7890-ghij-klmnopqrstuv
```

#### Configure the Tunnel

Create/edit `~/.cloudflared/config.yml`:

```yaml
tunnel: 12345abc-def6-7890-ghij-klmnopqrstuv  # Your tunnel ID
credentials-file: /home/username/.cloudflared/12345abc-def6-7890-ghij-klmnopqrstuv.json

# Map your domain to localhost:8080
ingress:
  - hostname: fms-api.yourdomain.com
    service: http://localhost:8080
  - service: http_status:404
```

#### Start the Tunnel
```bash
# Run in foreground (for testing)
cloudflared tunnel run fms-dev

# Or run as a service (recommended)
cloudflared service install
sudo systemctl start cloudflared
```

#### Update DNS
In Cloudflare dashboard, create a CNAME record:
- Name: `fms-api`
- Target: `12345abc-def6-7890-ghij-klmnopqrstuv.cfargotunnel.com`
- Proxy status: Enabled (orange cloud)

Now your API is accessible at `https://fms-api.yourdomain.com`

### 6. Run the Server

#### Development Mode (with live reload)
```bash
# Uses Air for automatic restart on file changes
make run

# Or directly:
air
```

#### Production Mode
```bash
# Build binary
make build

# Run binary
./bin/fms-server

# Or run directly:
go run cmd/server/main.go
```

### 7. Verify Setup

```bash
# Health check
curl https://fms-api.yourdomain.com/health

# Should return:
{
  "success": true,
  "status": "ok",
  "version": "1.0.0",
  "environment": "development",
  "timestamp": "2026-02-11T..."
}
```

## Database Schema

### Core Tables

| Table | Purpose |
|-------|---------|
| `users` | User accounts with Firebase auth, roles, preferences |
| `authorities` | Command centers with location and jurisdiction radius |
| `teams` | Response units under authorities (no location/radius) |
| `team_members` | Users assigned to teams with roles (member, lead) |
| `emergencies` | Emergency requests with full lifecycle tracking |
| `emergency_authority_assignments` | Which authority handles each emergency |
| `emergency_events` | Audit log for emergency status changes |
| `devices` | IoT sensor devices |
| `device_readings` | Sensor data (water surface distance, rain, temperature, etc.) |
| `alerts` | Generated alerts from devices or emergencies |
| `notifications` | Push/email notifications sent to users |
| `permissions` | RBAC permission definitions |

### Role Hierarchy

```
admin
    └── creates/manages Authorities
            └── Authority (has responder_admin user, center_lat/lon, response_radius_km)
                    └── Teams (belong to authority, no location/radius)
                            └── Team Members (lead/member)
                                    └── respond to Emergencies
```

## API Documentation

See [docs/API_INTEGRATION.md](docs/API_INTEGRATION.md) for complete API reference.

### Quick API Overview

| Endpoint | Method | Auth | Description |
|----------|--------|------|-------------|
| `/health` | GET | No | Health check |
| `/auth/firebase` | POST | No | Login/register with Firebase token |
| `/auth/me` | GET | Yes | Get current user |
| `/emergency/trigger` | POST | Yes | Create emergency request |
| `/emergency/mine` | GET | Yes | Get user's active emergency |
| `/emergency/{id}/accept` | POST | Authority+ | Accept emergency |
| `/emergency/{id}/assign` | POST | Admin+ | Assign to responder |
| `/emergency/{id}/resolve` | POST | Authority+ | Mark as resolved |
| `/teams` | GET | Admin+ | List teams |
| `/teams` | POST | Admin | Create team |
| `/teams/{id}/members` | GET | Admin+ | List team members |
| `/notifications` | GET | Yes | Get user notifications |
| `/weather/{lat}/{lon}` | GET | Yes | Weather data |

### Authentication

All protected endpoints require Firebase ID Token in header:
```
Authorization: Bearer <firebase_id_token>
```

## Development Workflow

### Running Tests
```bash
# Run all tests
make test

# Run with coverage
make test-coverage
```

### Linting
```bash
make lint
```

### Database Operations
```bash
# Start database
make db-start

# Stop database
make db-stop

# View logs
make logs

# Run migrations up
make migrate-up

# Run migrations down (rollback 1)
make migrate-down

# Create new migration
make migrate-create NAME=add_new_feature

# Query database
make query QUERY="SELECT * FROM users LIMIT 5"

# Seed verified QA role-based accounts
make seed-test-accounts

# Dry-run full environment cleanup
make cleanup-environment ARGS="--target local"
```

See [docs/TEST_ACCOUNTS.md](docs/TEST_ACCOUNTS.md) for the seeded account list and login pattern.
See [docs/CLEANUP_ENVIRONMENTS.md](docs/CLEANUP_ENVIRONMENTS.md) for the destructive cleanup workflow.

### Creating Migrations
```bash
# Create a new migration file
make migrate-create NAME=add_user_preferences

# This creates:
# - migrations/000004_add_user_preferences.up.sql
# - migrations/000004_add_user_preferences.down.sql

# Edit the files, then:
make migrate-up
```

## Mobile & Web App Integration

### For Flutter Mobile App

1. **Base URL**: Set to your Cloudflare tunnel URL
   ```dart
   const String apiBaseUrl = 'https://fms-api.yourdomain.com/api/v1';
   ```

2. **Firebase Setup**: Add your Firebase project config in `google-services.json` (Android) and `GoogleService-Info.plist` (iOS)

3. **Authentication**: Use Firebase Auth, then send ID token to backend
   ```dart
   final idToken = await FirebaseAuth.instance.currentUser?.getIdToken();
   // Send in header: Authorization: Bearer $idToken
   ```

4. **Real-time Updates**: Listen to Firebase RTDB for emergency status changes
   ```dart
   FirebaseDatabase.instance.ref('emergencies/{id}/info').onValue.listen((event) {
     // Handle real-time updates
   });
   ```

### For React Web App

1. **Base URL**: Set to your Cloudflare tunnel URL
   ```javascript
   const API_BASE_URL = 'https://fms-api.yourdomain.com/api/v1';
   ```

2. **Authentication**: Same as mobile - use Firebase Auth

3. **Real-time Updates**: Use Firebase SDK
   ```javascript
   import { onValue, ref } from 'firebase/database';
   onValue(ref(db, 'emergencies/' + emergencyId + '/info'), (snapshot) => {
     const data = snapshot.val();
     // Update UI
   });
   ```

## Environment Variables Reference

| Variable | Required | Description |
|----------|----------|-------------|
| `SERVER_HOST` | Yes | Server bind address (0.0.0.0 for all interfaces) |
| `SERVER_PORT` | Yes | Server port (8080 default) |
| `DATABASE_URL` | Yes | PostgreSQL connection string |
| `JWT_SECRET` | Yes | Secret for JWT token signing |
| `MAPBOX_ACCESS_TOKEN` | Yes | For satellite imagery and maps |
| `OPENWEATHERMAP_API_KEY` | Yes | For weather data |
| `FCM_CREDENTIALS_PATH` | Yes | Path to Firebase service account JSON |
| `FCM_PROJECT_ID` | Yes | Firebase project ID |
| `FIREBASE_DATABASE_URL` | Yes | Firebase RTDB URL |
| `SENDGRID_API_KEY` | No | For email notifications |
| `MQTT_BROKER_URL` | No | For IoT device connectivity |
| `LOG_LEVEL` | No | debug/info/warn/error |
| `APP_ENV` | No | development/staging/production |

## Troubleshooting

### Database Connection Issues
```bash
# Check if PostgreSQL is running
docker ps

# Check logs
docker logs fms-postgres

# Reset database (WARNING: deletes all data)
make db-stop
docker volume rm fms-server_postgres_data
make db-start
make migrate-up
```

### Migration Issues
```bash
# Force migration version (if stuck)
migrate -path ./migrations -database "postgres://fms_user:password@localhost:5432/fms?sslmode=disable" force 1

# Check dirty state
psql "postgres://fms_user:password@localhost:5432/fms?sslmode=disable" -c "SELECT * FROM schema_migrations;"
```

### Cloudflare Tunnel Issues
```bash
# Check tunnel status
cloudflared tunnel info fms-dev

# Restart tunnel
cloudflared tunnel run fms-dev

# Check logs
cloudflared tunnel tail fms-dev
```

### Firebase Issues
- Verify service account JSON path is correct and absolute
- Check Firebase project settings for correct RTDB URL
- Ensure Authentication providers are enabled (Google, Email/Password)

## Production Deployment

### Checklist
- [ ] Change `JWT_SECRET` to strong random string
- [ ] Set `APP_ENV=production`
- [ ] Set `LOG_LEVEL=info` or `warn`
- [ ] Use managed PostgreSQL with PostGIS (AWS RDS, Google Cloud SQL)
- [ ] Use managed MQTT broker (EMQX Cloud, HiveMQ)
- [ ] Configure proper firewall rules
- [ ] Set up monitoring (Prometheus/Grafana)
- [ ] Configure backup strategy for database
- [ ] Use HTTPS with valid SSL certificate
- [ ] Set up CI/CD pipeline

### Docker Production Build
```dockerfile
FROM golang:1.25-alpine AS builder
WORKDIR /app
COPY go.mod go.sum ./
RUN go mod download
COPY . .
RUN CGO_ENABLED=0 GOOS=linux go build -o fms-server cmd/server/main.go

FROM alpine:latest
RUN apk --no-cache add ca-certificates
WORKDIR /root/
COPY --from=builder /app/fms-server .
EXPOSE 8080
CMD ["./fms-server"]
```

## License

TODO

## Support

For issues or questions:
- Check [docs/API_INTEGRATION.md](docs/API_INTEGRATION.md) for API details
- Review this README for setup instructions
- Open an issue in the repository
