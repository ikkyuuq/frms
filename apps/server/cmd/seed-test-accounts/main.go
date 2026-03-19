// Package main implements a CLI tool for seeding QA test accounts.
//
// This tool creates deterministic test users in Firebase Auth and PostgreSQL,
// useful for automated end-to-end testing and staging environment setup.
//
// Safety:
//   - Refuses to run in production unless ALLOW_TEST_ACCOUNT_SEED_IN_PRODUCTION=true is set.
//   - Requires DATABASE_URL, FCM_CREDENTIALS_JSON, FCM_PROJECT_ID, and FIREBASE_DATABASE_URL.
//
// Output:
//   - Prints created account credentials (email, password, role) to stdout.
//   - Prints the authority and team IDs created for the test data.
package main

import (
	"context"
	"fmt"
	"os"
	"time"

	"github.com/fms/fms-server/internal/client"
	"github.com/fms/fms-server/internal/config"
	"github.com/fms/fms-server/internal/database"
	"github.com/fms/fms-server/internal/seed"
	"github.com/fms/fms-server/internal/util"
	"github.com/joho/godotenv"
)

// main loads environment variables, validates the environment is safe for
// seeding, connects to PostgreSQL and Firebase Auth, then delegates to the
// test account seeder to create deterministic QA users.
func main() {
	_ = godotenv.Load()

	env := util.GetEnv("APP_ENV", "development")
	log := util.InitLogger(env)

	// Production guard: seeding test accounts in production requires explicit opt-in
	if env == "production" && util.GetEnv("ALLOW_TEST_ACCOUNT_SEED_IN_PRODUCTION", "") != "true" {
		log.Fatal().Msg("Refusing to seed QA accounts in production without ALLOW_TEST_ACCOUNT_SEED_IN_PRODUCTION=true")
	}

	dbConfig := config.DatabaseConfig{
		URL:             util.GetEnv("DATABASE_URL", ""),
		MaxConns:        util.GetIntEnv("DATABASE_MAX_CONNS", 5),
		MinConns:        util.GetIntEnv("DATABASE_MIN_CONNS", 1),
		MaxConnLifetime: util.GetDurationEnv("DATABASE_MAX_CONN_LIFETIME", 60) * time.Minute,
		MaxConnIdleTime: util.GetDurationEnv("DATABASE_MAX_CONN_IDLE_TIME", 10) * time.Minute,
	}
	firebaseConfig := config.FirebaseConfig{
		Credentials: util.GetEnv("FCM_CREDENTIALS_JSON", ""),
		ProjectID:   util.GetEnv("FCM_PROJECT_ID", ""),
		DatabaseURL: util.GetEnv("FIREBASE_DATABASE_URL", ""),
	}

	if dbConfig.URL == "" {
		log.Fatal().Msg("DATABASE_URL is required")
	}
	if firebaseConfig.Credentials == "" {
		log.Fatal().Msg("FCM_CREDENTIALS_JSON is required")
	}
	if firebaseConfig.ProjectID == "" {
		log.Fatal().Msg("FCM_PROJECT_ID is required")
	}
	if firebaseConfig.DatabaseURL == "" {
		log.Fatal().Msg("FIREBASE_DATABASE_URL is required")
	}

	ctx := context.Background()

	pool, err := database.NewPool(dbConfig)
	if err != nil {
		log.Fatal().Err(err).Msg("Failed to connect to PostgreSQL")
	}
	defer pool.Close()

	firebaseApp := client.NewFirebaseApp(ctx, &firebaseConfig)
	authClient, err := firebaseApp.NewAuthClient(ctx)
	if err != nil {
		log.Fatal().Err(err).Msg("Failed to initialize Firebase Auth client")
	}

	domain := util.GetEnv("TEST_ACCOUNT_EMAIL_DOMAIN", "")
	seeder := seed.NewTestAccountSeeder(pool, authClient)
	summary, err := seeder.Seed(ctx, domain)
	if err != nil {
		log.Fatal().Err(err).Msg("Failed to seed QA test accounts")
	}

	fmt.Fprintln(os.Stdout, "Seeded QA test accounts successfully")
	fmt.Fprintf(os.Stdout, "Authority ID: %s\n", summary.AuthorityID)
	fmt.Fprintf(os.Stdout, "Team ID: %s\n", summary.TeamID)
	for _, account := range summary.Accounts {
		fmt.Fprintf(
			os.Stdout,
			"- %s | email=%s | password=%s | role=%s",
			account.Key,
			account.Email,
			account.Password,
			account.Role,
		)
		if account.TeamRole != nil {
			fmt.Fprintf(os.Stdout, " | team_role=%s", *account.TeamRole)
		}
		fmt.Fprintln(os.Stdout)
	}
}
