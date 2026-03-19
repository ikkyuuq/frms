package util

import (
	"os"
	"sync"
	"time"

	"github.com/rs/zerolog"
	"github.com/rs/zerolog/log"
)

var (
	Logger     zerolog.Logger
	loggerOnce sync.Once
)

// InitLogger initializes the global logger with configuration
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

// GetLogger returns the global logger instance
func GetLogger() zerolog.Logger {
	return Logger
}
