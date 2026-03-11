.PHONY: run test lint migrate-up migrate-down migrate-create clean seed-test-accounts cleanup-environment

include .env

# Run the server (development mode with live reload)
run:
	air

# Run tests
test:
	go test -v ./...

# Run tests with coverage
test-coverage:
	go test -cover ./...

# Run linter
lint:
	golangci-lint run

# Run migrations init
migrate-init:
	migrate -path ./migrations -database "$(DATABASE_URL)" force 12

# Run migrations up
migrate-up:
	migrate -path ./migrations -database "$(DATABASE_URL)" up

# Run migrations down
migrate-down:
	migrate -path ./migrations -database "$(DATABASE_URL)" down 1

# Look up tables
query:
	psql $(DATABASE_URL) -c "$(QUERY)"

# Create new migration
migrate-create:
	migrate create -ext sql -dir migrations -seq $(NAME)

# Build binary
build:
	go build -o bin/fms-server cmd/server/main.go

# Seed QA test accounts in Firebase and PostgreSQL
seed-test-accounts:
	go run ./cmd/seed-test-accounts

# Clean PostgreSQL + Firebase data with safety confirmations
cleanup-environment:
	go run ./cmd/cleanup-environment $(ARGS)

# Clean build artifacts
clean:
	rm -rf bin/ tmp/

# Start database
db-start:
	docker-compose up -d

# Stop database
db-stop:
	docker-compose down

# View logs
logs:
	docker-compose logs -f
