package util

import (
	"os"
	"time"

	"github.com/rs/zerolog"
	"github.com/rs/zerolog/log"
)

var Logger zerolog.Logger

// InitLogger initializes the global logger with configuration
func InitLogger(env string) zerolog.Logger {
	// Set global log level based on environment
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

	// Set as global logger
	Logger = logger
	log.Logger = logger

	return logger
}

// GetLogger returns the global logger instance
func GetLogger() zerolog.Logger {
	return Logger
}
