package database

import (
	"context"
	"time"

	"github.com/fms/fms-server/internal/config"
	"github.com/fms/fms-server/internal/util"
	"github.com/jackc/pgx/v5/pgxpool"
)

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

	// Fail fast during startup so the service does not accept traffic with a
	// broken DB connection that would only fail on first real query.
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
