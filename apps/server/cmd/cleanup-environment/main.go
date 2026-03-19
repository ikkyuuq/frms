// Package main implements a CLI tool for cleaning up FRMS environment data.
//
// This tool safely removes data from PostgreSQL, Firebase Auth, and Firebase
// Realtime Database. It supports both dry-run (default) and execution modes
// with multiple layers of safety confirmation to prevent accidental data loss.
//
// Components:
//   - postgres:     Truncates all application tables (preserves schema_migrations and spatial_ref_sys).
//   - firebase-auth: Deletes all Firebase Auth users in batches.
//   - firebase-rtdb: Clears the entire Firebase Realtime Database.
//
// Safety mechanisms:
//   - Defaults to dry-run mode; requires --execute flag to perform changes.
//   - Requires --yes to acknowledge destructive operations.
//   - Requires --confirm-project-id and --confirm-database to match the target.
//   - Production cleanup additionally requires ALLOW_PRODUCTION_CLEANUP=true and
//     --confirm-production=delete-production-data.
//   - Prevents mismatches between APP_ENV and --target flag.
package main

import (
	"context"
	"flag"
	"fmt"
	"net/url"
	"os"
	"sort"
	"strings"
	"time"

	"github.com/fms/fms-server/internal/client"
	"github.com/fms/fms-server/internal/config"
	"github.com/fms/fms-server/internal/database"
	"github.com/fms/fms-server/internal/util"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/joho/godotenv"
)

const (
	componentPostgres      = "postgres"
	componentFirebaseAuth  = "firebase-auth"
	componentFirebaseRTDB  = "firebase-rtdb"
	productionConfirmValue = "delete-production-data"
	// userDeleteBatchSize is the number of Firebase Auth users deleted per API call.
	userDeleteBatchSize = 1000
	// userDeleteBatchDelay avoids hitting Firebase rate limits between batches.
	userDeleteBatchDelay = 1100 * time.Millisecond
)

// allComponents defines the canonical order for cleanup component execution.
var allComponents = []string{
	componentPostgres,
	componentFirebaseAuth,
	componentFirebaseRTDB,
}

// cleanupOptions holds the parsed CLI flags controlling cleanup behavior.
type cleanupOptions struct {
	target            string
	envFile           string
	components        string
	execute           bool
	yes               bool
	confirmProjectID  string
	confirmDatabase   string
	confirmProduction string
	timeout           time.Duration
}

// cleanupPlan is the resolved configuration printed before execution begins.
type cleanupPlan struct {
	target       string
	envFile      string
	appEnv       string
	projectID    string
	databaseName string
	databaseHost string
	rtdbURL      string
	components   []string
}

// cleanupResult tracks the outcome of each cleanup component for summary reporting.
type cleanupResult struct {
	postgresTables    int
	firebaseAuthUsers int
	rtdbCleared       bool
}

// main parses CLI flags and runs the cleanup process, exiting with code 1 on failure.
func main() {
	opts := parseFlags()
	if err := run(opts); err != nil {
		fmt.Fprintf(os.Stderr, "Cleanup failed: %v\n", err)
		os.Exit(1)
	}
}

// parseFlags defines and parses the command-line flags for the cleanup tool.
func parseFlags() cleanupOptions {
	var opts cleanupOptions

	flag.StringVar(&opts.target, "target", "local", "Cleanup target: local or production")
	flag.StringVar(&opts.envFile, "env-file", "", "Optional environment file to load before cleanup")
	flag.StringVar(&opts.components, "components", "all", "Comma-separated components: all, postgres, firebase-auth, firebase-rtdb")
	flag.BoolVar(&opts.execute, "execute", false, "Execute cleanup instead of printing a dry-run plan")
	flag.BoolVar(&opts.yes, "yes", false, "Acknowledge destructive cleanup when used with --execute")
	flag.StringVar(&opts.confirmProjectID, "confirm-project-id", "", "Must match the configured Firebase project ID when using --execute")
	flag.StringVar(&opts.confirmDatabase, "confirm-database", "", "Must match the configured PostgreSQL database name when using --execute")
	flag.StringVar(&opts.confirmProduction, "confirm-production", "", "Required for production cleanup; must equal delete-production-data")
	flag.DurationVar(&opts.timeout, "timeout", 10*time.Minute, "Overall cleanup timeout")
	flag.Parse()

	return opts
}

// run resolves the cleanup plan, validates safety constraints, and either prints
// a dry-run summary or executes the cleanup against the configured components.
func run(opts cleanupOptions) error {
	target, err := normalizeTarget(opts.target)
	if err != nil {
		return err
	}

	envFileUsed, err := loadEnv(target, opts.envFile)
	if err != nil {
		return err
	}

	components, err := parseComponents(opts.components)
	if err != nil {
		return err
	}

	appEnv := strings.TrimSpace(util.GetEnv("APP_ENV", "development"))
	databaseURL := strings.TrimSpace(util.GetEnv("DATABASE_URL", ""))
	firebaseProjectID := strings.TrimSpace(util.GetEnv("FCM_PROJECT_ID", ""))
	firebaseCredentials := strings.TrimSpace(util.GetEnv("FCM_CREDENTIALS_JSON", ""))
	firebaseDatabaseURL := strings.TrimSpace(util.GetEnv("FIREBASE_DATABASE_URL", ""))

	if databaseURL == "" {
		return fmt.Errorf("DATABASE_URL is required")
	}
	if firebaseProjectID == "" {
		return fmt.Errorf("FCM_PROJECT_ID is required")
	}
	if firebaseCredentials == "" {
		return fmt.Errorf("FCM_CREDENTIALS_JSON is required")
	}
	if firebaseDatabaseURL == "" {
		return fmt.Errorf("FIREBASE_DATABASE_URL is required")
	}

	databaseName, databaseHost, err := summarizeDatabase(databaseURL)
	if err != nil {
		return err
	}

	plan := cleanupPlan{
		target:       target,
		envFile:      envFileUsed,
		appEnv:       appEnv,
		projectID:    firebaseProjectID,
		databaseName: databaseName,
		databaseHost: databaseHost,
		rtdbURL:      firebaseDatabaseURL,
		components:   components,
	}

	printPlan(plan, opts.execute)

	if err := validateExecution(opts, plan); err != nil {
		return err
	}

	if !opts.execute {
		fmt.Fprintln(os.Stdout, "Dry run only. Re-run with --execute --yes and the matching confirmation flags to perform cleanup.")
		return nil
	}

	ctx, cancel := context.WithTimeout(context.Background(), opts.timeout)
	defer cancel()

	dbConfig := config.DatabaseConfig{
		URL:             databaseURL,
		MaxConns:        5,
		MinConns:        1,
		MaxConnLifetime: 60 * time.Minute,
		MaxConnIdleTime: 10 * time.Minute,
	}
	firebaseConfig := config.FirebaseConfig{
		Credentials: firebaseCredentials,
		ProjectID:   firebaseProjectID,
		DatabaseURL: firebaseDatabaseURL,
	}

	result := cleanupResult{}

	if hasComponent(components, componentPostgres) {
		pool, err := database.NewPool(dbConfig)
		if err != nil {
			return fmt.Errorf("connect postgres: %w", err)
		}
		defer pool.Close()

		tableCount, err := truncateApplicationTables(ctx, pool)
		if err != nil {
			return fmt.Errorf("cleanup postgres: %w", err)
		}
		result.postgresTables = tableCount
	}

	if hasComponent(components, componentFirebaseAuth) || hasComponent(components, componentFirebaseRTDB) {
		firebaseApp := client.NewFirebaseApp(ctx, &firebaseConfig)

		if hasComponent(components, componentFirebaseAuth) {
			authClient, err := firebaseApp.NewAuthClient(ctx)
			if err != nil {
				return fmt.Errorf("initialize firebase auth client: %w", err)
			}

			deletedUsers, err := deleteAllFirebaseUsers(ctx, authClient)
			if err != nil {
				return fmt.Errorf("cleanup firebase auth: %w", err)
			}
			result.firebaseAuthUsers = deletedUsers
		}

		if hasComponent(components, componentFirebaseRTDB) {
			databaseClient, err := firebaseApp.NewDatabaseClient(ctx)
			if err != nil {
				return fmt.Errorf("initialize firebase database client: %w", err)
			}

			if err := databaseClient.Clear(ctx); err != nil {
				return fmt.Errorf("cleanup firebase rtdb: %w", err)
			}
			result.rtdbCleared = true
		}
	}

	printResult(plan, result)
	return nil
}

// normalizeTarget maps target aliases (e.g. "dev", "prod") to canonical values.
func normalizeTarget(target string) (string, error) {
	switch strings.ToLower(strings.TrimSpace(target)) {
	case "local", "development", "dev":
		return "local", nil
	case "production", "prod":
		return "production", nil
	default:
		return "", fmt.Errorf("invalid --target %q: must be local or production", target)
	}
}

// loadEnv overrides environment variables from a dotenv file, selecting a
// default file based on the target when no explicit file is provided.
func loadEnv(target, envFile string) (string, error) {
	if strings.TrimSpace(envFile) != "" {
		if err := godotenv.Overload(envFile); err != nil {
			return "", fmt.Errorf("load env file %s: %w", envFile, err)
		}
		return envFile, nil
	}

	defaultFile := ".env"
	if target == "production" {
		defaultFile = ".env.production"
	}

	if err := godotenv.Overload(defaultFile); err != nil {
		if os.IsNotExist(err) {
			return "", nil
		}
		return "", fmt.Errorf("load env file %s: %w", defaultFile, err)
	}

	return defaultFile, nil
}

// parseComponents parses a comma-separated component string, resolving aliases
// and returning the deduplicated list in canonical execution order.
func parseComponents(value string) ([]string, error) {
	value = strings.TrimSpace(strings.ToLower(value))
	if value == "" || value == "all" {
		return append([]string(nil), allComponents...), nil
	}

	aliases := map[string]string{
		"postgres":                componentPostgres,
		"postgresql":              componentPostgres,
		"db":                      componentPostgres,
		"database":                componentPostgres,
		"firebase-auth":           componentFirebaseAuth,
		"auth":                    componentFirebaseAuth,
		"firebase-authentication": componentFirebaseAuth,
		"firebase-rtdb":           componentFirebaseRTDB,
		"rtdb":                    componentFirebaseRTDB,
		"firebase-db":             componentFirebaseRTDB,
	}

	seen := make(map[string]bool, len(allComponents))
	components := make([]string, 0, len(allComponents))
	for _, part := range strings.Split(value, ",") {
		key := strings.TrimSpace(part)
		component, ok := aliases[key]
		if !ok {
			return nil, fmt.Errorf("unsupported component %q", key)
		}
		if seen[component] {
			continue
		}
		seen[component] = true
		components = append(components, component)
	}

	sort.SliceStable(components, func(i, j int) bool {
		return componentOrder(components[i]) < componentOrder(components[j])
	})

	return components, nil
}

// componentOrder returns the canonical sort position for a component string.
func componentOrder(component string) int {
	for i, value := range allComponents {
		if value == component {
			return i
		}
	}
	return len(allComponents)
}

// hasComponent reports whether the given component string is present in the list.
func hasComponent(components []string, want string) bool {
	for _, component := range components {
		if component == want {
			return true
		}
	}
	return false
}

// summarizeDatabase extracts the database name and host from a PostgreSQL connection URL.
func summarizeDatabase(rawURL string) (string, string, error) {
	parsed, err := url.Parse(rawURL)
	if err != nil {
		return "", "", fmt.Errorf("parse DATABASE_URL: %w", err)
	}

	databaseName := strings.TrimPrefix(parsed.Path, "/")
	if databaseName == "" {
		return "", "", fmt.Errorf("DATABASE_URL must include a database name")
	}

	return databaseName, parsed.Hostname(), nil
}

// printPlan outputs the cleanup plan summary to stdout before execution.
func printPlan(plan cleanupPlan, execute bool) {
	mode := "dry-run"
	if execute {
		mode = "execute"
	}

	envFile := plan.envFile
	if envFile == "" {
		envFile = "environment only"
	}

	fmt.Fprintf(os.Stdout, "Mode: %s\n", mode)
	fmt.Fprintf(os.Stdout, "Target: %s\n", plan.target)
	fmt.Fprintf(os.Stdout, "APP_ENV: %s\n", plan.appEnv)
	fmt.Fprintf(os.Stdout, "Env file: %s\n", envFile)
	fmt.Fprintf(os.Stdout, "Database: %s (%s)\n", plan.databaseName, plan.databaseHost)
	fmt.Fprintf(os.Stdout, "Firebase project: %s\n", plan.projectID)
	fmt.Fprintf(os.Stdout, "RTDB URL: %s\n", plan.rtdbURL)
	fmt.Fprintf(os.Stdout, "Components: %s\n", strings.Join(plan.components, ", "))
}

// validateExecution enforces all safety checks required before destructive cleanup.
func validateExecution(opts cleanupOptions, plan cleanupPlan) error {
	isProductionEnv := strings.EqualFold(plan.appEnv, "production")
	if plan.target == "production" && !isProductionEnv {
		return fmt.Errorf("refusing production cleanup because APP_ENV=%q", plan.appEnv)
	}
	if plan.target == "local" && isProductionEnv {
		return fmt.Errorf("APP_ENV=production but --target=local; rerun with --target production if intentional")
	}

	if !opts.execute {
		return nil
	}

	if !opts.yes {
		return fmt.Errorf("--yes is required with --execute")
	}
	if opts.confirmProjectID != plan.projectID {
		return fmt.Errorf("--confirm-project-id must exactly match %q", plan.projectID)
	}
	if opts.confirmDatabase != plan.databaseName {
		return fmt.Errorf("--confirm-database must exactly match %q", plan.databaseName)
	}

	if plan.target == "production" {
		if util.GetEnv("ALLOW_PRODUCTION_CLEANUP", "") != "true" {
			return fmt.Errorf("set ALLOW_PRODUCTION_CLEANUP=true before production cleanup")
		}
		if opts.confirmProduction != productionConfirmValue {
			return fmt.Errorf("--confirm-production must equal %q", productionConfirmValue)
		}
	}

	return nil
}

// truncateApplicationTables truncates all public application tables, preserving
// schema_migrations and spatial_ref_sys. Returns the number of tables truncated.
func truncateApplicationTables(ctx context.Context, pool *pgxpool.Pool) (int, error) {
	rows, err := pool.Query(ctx, `
		SELECT format('%I.%I', schemaname, tablename)
		FROM pg_tables
		WHERE schemaname = 'public'
		  AND tablename NOT IN ('schema_migrations', 'spatial_ref_sys')
		ORDER BY tablename
	`)
	if err != nil {
		return 0, err
	}
	defer rows.Close()

	tables := make([]string, 0)
	for rows.Next() {
		var table string
		if err := rows.Scan(&table); err != nil {
			return 0, err
		}
		tables = append(tables, table)
	}
	if err := rows.Err(); err != nil {
		return 0, err
	}

	if len(tables) == 0 {
		return 0, nil
	}

	// TRUNCATE with RESTART IDENTITY resets sequences and CASCADE handles FK dependencies
	statement := "TRUNCATE TABLE " + strings.Join(tables, ", ") + " RESTART IDENTITY CASCADE"
	if _, err := pool.Exec(ctx, statement); err != nil {
		return 0, err
	}

	return len(tables), nil
}

// deleteAllFirebaseUsers deletes all Firebase Auth users in batches, sleeping
// between batches to avoid Firebase rate limits. Returns the total count deleted.
func deleteAllFirebaseUsers(ctx context.Context, authClient *client.AuthClient) (int, error) {
	uids, err := authClient.ListUserUIDs(ctx)
	if err != nil {
		return 0, err
	}

	deleted := 0
	for start := 0; start < len(uids); start += userDeleteBatchSize {
		end := start + userDeleteBatchSize
		if end > len(uids) {
			end = len(uids)
		}

		result, err := authClient.DeleteUsers(ctx, uids[start:end])
		if err != nil {
			return deleted, err
		}
		if result.FailureCount > 0 {
			return deleted, fmt.Errorf("failed to delete %d Firebase Auth users", result.FailureCount)
		}

		deleted += result.SuccessCount
		if end < len(uids) {
			time.Sleep(userDeleteBatchDelay)
		}
	}

	return deleted, nil
}

// printResult outputs the cleanup summary to stdout after successful execution.
func printResult(plan cleanupPlan, result cleanupResult) {
	fmt.Fprintln(os.Stdout, "Cleanup completed successfully")
	if hasComponent(plan.components, componentPostgres) {
		fmt.Fprintf(os.Stdout, "- PostgreSQL: truncated %d application tables in %s\n", result.postgresTables, plan.databaseName)
	}
	if hasComponent(plan.components, componentFirebaseAuth) {
		fmt.Fprintf(os.Stdout, "- Firebase Auth: deleted %d users from %s\n", result.firebaseAuthUsers, plan.projectID)
	}
	if hasComponent(plan.components, componentFirebaseRTDB) {
		status := "cleared"
		if !result.rtdbCleared {
			status = "not changed"
		}
		fmt.Fprintf(os.Stdout, "- Firebase RTDB: %s at %s\n", status, plan.rtdbURL)
	}
}
