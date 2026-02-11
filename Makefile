# FMS - Flood Management System
# Unified Makefile for monorepo

.PHONY: help install dev build test clean db-start db-stop db-migrate

# Default target
help:
	@echo "FMS - Flood Management System"
	@echo ""
	@echo "Available commands:"
	@echo "  make install       - Install all dependencies"
	@echo "  make dev           - Show instructions for starting all services"
	@echo "  make dev-server    - Start Go server only"
	@echo "  make dev-web       - Start Web app only"
	@echo "  make dev-mobile    - Start Mobile app only"
	@echo "  make build         - Build all projects"
	@echo "  make test          - Run all tests"
	@echo "  make db-start      - Start PostgreSQL database"
	@echo "  make db-stop       - Stop PostgreSQL database"
	@echo "  make db-migrate    - Run database migrations"
	@echo "  make clean         - Clean build artifacts"

# Install dependencies
install:
	@echo "📦 Installing dependencies..."
	@echo ""
	@echo "Installing server dependencies..."
	cd apps/server && go mod download
	@echo ""
	@echo "Installing web dependencies..."
	cd apps/web && bun install || npm install
	@echo ""
	@echo "Installing mobile dependencies..."
	cd apps/mobile && flutter pub get
	@echo ""
	@echo "✅ All dependencies installed!"

# Database operations
db-start:
	@echo "🐘 Starting PostgreSQL..."
	docker-compose up -d postgres
	@echo ""
	@echo "PostgreSQL: localhost:5432"

db-stop:
	@echo "🛑 Stopping PostgreSQL..."
	docker-compose down

db-migrate:
	@echo "🔄 Running database migrations..."
	cd apps/server && make migrate-up

db-reset:
	@echo "🔄 Resetting database..."
	cd apps/server && make migrate-down && make migrate-up

# Environment sync
sync-env:
	@echo "🔄 Syncing environment files..."
	@tools/scripts/sync-env.sh

# Development servers
dev-server: sync-env
	@echo "🚀 Starting Go server..."
	cd apps/server && make run

dev-web: sync-env
	@echo "🌐 Starting Web app..."
	cd apps/web && bun dev || npm run dev

dev-mobile: sync-env
	@echo "📱 Starting Mobile app..."
	cd apps/mobile && flutter run

# Run all (in separate terminals - you'll need to run these manually)
dev:
	@echo "Open 3 terminals and run:"
	@echo "  Terminal 1: make dev-server"
	@echo "  Terminal 2: make dev-web"
	@echo "  Terminal 3: make dev-mobile"
	@echo ""
	@echo "Or use tmux/iterm with split panes"

# Build commands
build-server:
	@echo "🔨 Building server..."
	cd apps/server && go build -o bin/server ./cmd/server

build-web:
	@echo "🔨 Building web..."
	cd apps/web && bun run build || npm run build

build-mobile:
	@echo "🔨 Building mobile..."
	cd apps/mobile && flutter build apk --release

build: build-server build-web
	@echo "✅ Build complete!"

# Test commands
test-server:
	@echo "🧪 Testing server..."
	cd apps/server && go test ./...

test-web:
	@echo "🧪 Testing web..."
	cd apps/web && bun test || npm test

test-mobile:
	@echo "🧪 Testing mobile..."
	cd apps/mobile && flutter test

test: test-server
	@echo "✅ Tests complete!"

# Lint commands
lint-server:
	@echo "🔍 Linting server..."
	cd apps/server && make lint

lint-web:
	@echo "🔍 Linting web..."
	cd apps/web && bun run lint || npm run lint

lint-mobile:
	@echo "🔍 Linting mobile..."
	cd apps/mobile && flutter analyze

lint: lint-server lint-web lint-mobile
	@echo "✅ Linting complete!"

# Clean build artifacts
clean:
	@echo "🧹 Cleaning build artifacts..."
	cd apps/server && rm -rf bin/
	cd apps/web && rm -rf dist/
	cd apps/mobile && flutter clean
	docker-compose down -v
	@echo "✅ Clean complete!"

# Full reset (DANGER - deletes data)
reset: clean db-reset
	@echo "🔄 Full reset complete!"
