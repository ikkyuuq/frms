// Package util provides shared helper functions and common infrastructure.
//
// This file initializes the application-wide zerolog logger with
// environment-aware formatting. In development, logs are written to stdout with
// colorized, human-readable output. In staging and production, JSON-structured
// output is used for machine-parseable logging.
package util

import (
	"os"
	"sync"
	"time"

	"github.com/rs/zerolog"
	"github.com/rs/zerolog/log"
)

// Logger is the global logger instance initialized once by InitLogger.
// Use GetLogger to access it from any package.
var (
	Logger     zerolog.Logger
	loggerOnce sync.Once
)

// InitLogger initializes the global logger singleton based on the application
// environment. Log levels per environment:
//   - production: InfoLevel (JSON output)
//   - staging:    DebugLevel (JSON output)
//   - development: TraceLevel (colorized console output)
//
// Safe to call multiple times; only the first call takes effect.
func InitLogger(env string) zerolog.Logger {
	loggerOnce.Do(func() {
		var level zerolog.Level
		switch env {
		case "production":
			level = zerolog.InfoLevel
		case "staging":
			level = zerolog.DebugLevel
		case "development":
			level = zerolog.TraceLevel
		default:
			level = zerolog.DebugLevel
		}

		zerolog.SetGlobalLevel(level)
		zerolog.TimeFieldFormat = time.RFC3339

		var logger zerolog.Logger
		if env == "development" {
			consoleWriter := zerolog.ConsoleWriter{
				Out:        os.Stdout,
				TimeFormat: "15:04:05",
				NoColor:    false,
			}
			logger = zerolog.New(consoleWriter).
				Level(level).
				With().
				Timestamp().
				Caller().
				Logger()
		} else {
			logger = zerolog.New(os.Stdout).
				Level(level).
				With().
				Timestamp().
				Caller().
				Logger()
		}

		Logger = logger
		log.Logger = logger
	})

	return Logger
}

// GetLogger returns the global logger instance. Returns a zero-value logger
// if InitLogger has not yet been called.
func GetLogger() zerolog.Logger {
	return Logger
}
