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
├── .env.example           # Shared environment variables
├── docker-compose.yml     # Unified local development
├── Makefile               # Build orchestration
└── README.md
```

## Quick Start

```bash
# 1. Setup environment (one time)
cp .env.example .env
# Edit .env with your actual values

# 2. Install dependencies
make install

# 3. Start all services
make dev
```

## Environment Configuration

This monorepo uses **shared environment variables** across all apps:

### Setup

```bash
# Copy the root .env.example to .env
cp .env.example .env

# Edit .env and fill in your values
[nvim, vim, nano, code] .env  # or use your editor
```

### Shared Variables (in root `.env`)

All apps share these common variables:

```bash
# Firebase Configuration (all platforms)
FIREBASE_PROJECT_ID=your_project_id
FIREBASE_API_KEY=your_api_key
FIREBASE_AUTH_DOMAIN=your_project.firebaseapp.com
FIREBASE_STORAGE_BUCKET=your_project.firebasestorage.app
FIREBASE_MESSAGING_SENDER_ID=your_sender_id
FIREBASE_APP_ID=your_app_id
FIREBASE_DATABASE_URL=https://your_project.firebaseio.com

# API & Services (mobile & web)
API_BASE_URL=https://your-api-domain.com
MAPBOX_ACCESS_TOKEN=pk.your_mapbox_token

# Database (server only)
DATABASE_URL=postgres://fms:fms_password@localhost:5432/fms?sslmode=disable

# Email (server only)
SENDGRID_API_KEY=SG.your_sendgrid_key
EMAIL_FROM_ADDRESS=noreply@your-domain.com
```

### Environment Files Location

```
./.env                          # Root - shared variables (YOU CREATE THIS)
./.env.example                  # Root - template (committed to git)
apps/server/.env               # Server overrides (optional)
apps/web/.env                  # Web overrides (optional)  
apps/mobile/.env               # Mobile overrides (optional)
```

## Development

### Prerequisites

- **Server**: Go 1.21+, Docker, PostgreSQL 15+
- **Web**: Node.js 20+, Bun or npm
- **Mobile**: Flutter 3.10+, Android Studio/Xcode

### Environment Setup

1. **Create root .env file:**
```bash
cp .env.example .env
# Edit .env with your Firebase, API, and database credentials
```

2. **Configure Firebase** (all apps share same Firebase project):
   - Copy `google-services.json` to `apps/mobile/android/app/`
   - Copy `GoogleService-Info.plist` to `apps/mobile/ios/Runner/`
   - Place service account key at root for server

3. **Start database:**
```bash
make db-start
```

### Install dependencies

```bash
# Install all dependencies for all services
make install
```

### Running Services

```bash
# Terminal 1: Server
make dev-server

# Terminal 2: Web
make dev-web

# Terminal 3: Mobile
make dev-mobile
```

## Available Commands

```bash
make help              # Show all commands
make install           # Install all dependencies
make dev               # Show instructions for starting all services
make dev-server        # Start Go server
make dev-web          # Start React web app
make dev-mobile       # Start Flutter mobile
make build            # Build all projects
make test             # Run all tests
make db-start         # Start PostgreSQL & Redis
make db-migrate       # Run database migrations
make lint             # Lint all projects
make clean            # Clean build artifacts
```

## Architecture

- **API**: RESTful API at `/api/v1/*`
- **Auth**: Firebase Authentication (shared across all platforms)
- **Database**: PostgreSQL + PostGIS for persistence
- **Real-time**: Firebase Realtime Database for live updates
- **Notifications**: Firebase Cloud Messaging (FCM), Twilio Email Messaging

## API Endpoints

See `apps/server/internal/handler/` for full routing.

Key endpoints:
- `POST /api/v1/emergency` - Create emergency
- `GET /api/v1/emergency` - List emergencies
- `POST /api/v1/emergency/{id}/accept` - Accept emergency
- `POST /api/v1/emergency/{id}/assign` - Assign team

## License

Private - Internal use only
