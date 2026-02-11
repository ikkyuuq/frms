# FMS - Flood Management System

Unified monorepo for the Flood Management System.

## Structure

```
fms/
├── apps/
│   ├── mobile/          # Flutter mobile app (iOS, Android)
│   ├── web/             # React web dashboard (Vite + TypeScript)
│   └── server/          # Go backend API server
├── packages/
│   └── shared-types/    # Shared API types (future)
├── docker-compose.yml     # Unified local development
├── Makefile               # Build orchestration
└── README.md
```

## Quick Start

```bash
# Start all services for local development
make dev

# Or start individually:
make dev-server    # Go server + PostgreSQL
make dev-web       # React web app
make dev-mobile    # Flutter mobile
```

## Development

### Prerequisites

- **Server**: Go 1.21+, Docker, PostgreSQL 15+
- **Web**: Node.js 20+, Bun or npm
- **Mobile**: Flutter 3.10+, Android Studio/Xcode

### Environment Setup

1. Copy environment files:
```bash
cp apps/server/.env.example apps/server/.env
cp apps/web/.env.example apps/web/.env
# Mobile uses firebase_options.dart (see docs)
```

2. Configure Firebase (all apps share same Firebase project)

3. Start database:
```bash
cd apps/server && docker-compose up -d
```

### Running Services

```bash
# Terminal 1: Server
cd apps/server && make run

# Terminal 2: Web
cd apps/web && bun dev

# Terminal 3: Mobile
cd apps/mobile && flutter run
```

## Architecture

- **API**: RESTful API at `/api/v1/*`
- **Auth**: Firebase Authentication (shared across all platforms)
- **Database**: PostgreSQL + PostGIS for persistence
- **Real-time**: Firebase Realtime Database for live updates
- **Notifications**: Firebase Cloud Messaging (FCM)

## API Endpoints

See `apps/server/internal/handler/` for full routing.

Key endpoints:
- `POST /api/v1/emergency` - Create emergency
- `GET /api/v1/emergency` - List emergencies
- `POST /api/v1/emergency/{id}/accept` - Accept emergency
- `POST /api/v1/emergency/{id}/assign` - Assign team

## License

Private - Internal use only
