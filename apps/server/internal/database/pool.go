// Package database provides PostgreSQL connection pool initialization.
//
// This package creates a pgxpool connection pool configured with the parameters
// supplied by the application config (min/max connections, lifetime, idle timeout).
// The pool is validated with a ping before being returned to the caller.
package database

import (
	"context"
	"time"

	"github.com/fms/fms-server/internal/config"
	"github.com/fms/fms-server/internal/util"
	"github.com/jackc/pgx/v5/pgxpool"
)

// NewPool creates and validates a new PostgreSQL connection pool from the given
// database configuration. It pings the database before returning to ensure the
// connection is usable, closing the pool on failure.
func NewPool(db config.DatabaseConfig) (*pgxpool.Pool, error) {
	log := util.GetLogger()

	cfg, err := pgxpool.ParseConfig(db.URL)
	if err != nil {
		log.Error().Err(err).Msg("Failed to parse database URL")
		return nil, err
	}
	cfg.MaxConnIdleTime = db.MaxConnIdleTime
	cfg.MaxConnLifetime = db.MaxConnLifetime
	cfg.MaxConns = db.MaxConns
	cfg.MinConns = db.MinConns
	cfg.HealthCheckPeriod = time.Minute

	conn, err := pgxpool.NewWithConfig(context.Background(), cfg)
	if err != nil {
		log.Error().Err(err).Msg("Failed to create database connection pool")
		return nil, err
	}

	// Validate the connection is alive before handing it off to the caller
	pingCtx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	if err := conn.Ping(pingCtx); err != nil {
		conn.Close()
		log.Error().Err(err).Msg("Failed to ping database")
		return nil, err
	}

	log.Info().
		Int32("max_conns", cfg.MaxConns).
		Int32("min_conns", cfg.MinConns).
		Msg("Database connection pool established")

	return conn, nil
}
