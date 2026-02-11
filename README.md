# FMS - Flood Management System

Unified monorepo for the Flood Management System.

## Structure

```
fms/
├── apps/
│   ├── mobile/          # Flutter mobile app (iOS, Android)
│   ├── web/             # React web dashboard (Vite + TypeScript)
│   └── server/          # Go backend API server
├── .env.example           # Master reference (all variables)
├── docker-compose.yml     # Unified local development
├── Makefile               # Build orchestration
└── README.md
```

## Quick Start

```bash
# 1. Setup environment files for each app
cp apps/server/.env.example apps/server/.env
cp apps/web/.env.example apps/web/.env
cp apps/mobile/.env.example apps/mobile/.env
# Edit each .env with your values

# 2. Install dependencies
make install

# 3. Start services
make db-start
make db-migrate

# Terminal 1 (Server)
make dev-server
# Terminal 2 (Web)
make dev-web
# Terminal 3 (Mobile)
make dev-mobile
```

## Environment Setup

Each app has its own `.env` file with only the variables it needs:

| App | File | Variables |
|-----|------|-----------|
| **Server** | `apps/server/.env` | Database, Firebase Admin, MQTT, Email |
| **Web** | `apps/web/.env` | Firebase (VITE_), API URL, Mapbox |
| **Mobile** | `apps/mobile/.env` | Firebase, API URL, Mapbox |

## Development

### Prerequisites

- **Server**: Go 1.21+, Docker, PostgreSQL 15+
- **Web**: Node.js 20+, Bun or npm
- **Mobile**: Flutter 3.10+, Android Studio/Xcode

## Available Commands

```bash
make help              # Show all commands
```

## Architecture

- **API**: RESTful API at `/api/v1/*`
- **Auth**: Firebase Authentication (shared across all platforms)
- **Database**: PostgreSQL + PostGIS for persistence
- **Real-time**: Firebase Realtime Database for live updates
- **Notifications**: Firebase Cloud Messaging (FCM), Twilio Email Messaging

## License

Private - Internal use only
