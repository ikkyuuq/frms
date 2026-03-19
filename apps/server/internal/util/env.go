// Package util provides shared helper functions and common infrastructure.
//
// This file contains environment variable accessors that return typed values
// with fallback defaults. These helpers centralize environment parsing and
// prevent silent type conversion errors.
package util

import (
	"os"
	"strconv"
	"time"
)

// GetEnv returns the value of the environment variable named by key, or
// defaultValue if the variable is not set or empty.
func GetEnv(key, defaultValue string) string {
	if value := os.Getenv(key); value != "" {
		return value
	}
	return defaultValue
}

// GetIntEnv reads an environment variable as an int32, falling back to
// defaultValue if the variable is unset or cannot be parsed.
func GetIntEnv(key string, defaultValue int32) int32 {
	if value := os.Getenv(key); value != "" {
		if intVal, err := strconv.Atoi(value); err == nil {
			return int32(intVal)
		}
	}
	return defaultValue
}

// GetDurationEnv reads an environment variable as a raw time.Duration (integer),
// falling back to defaultValue. Callers typically multiply the result by a
// time unit (e.g. * time.Minute, * time.Second) to produce the final duration.
func GetDurationEnv(key string, defaultValue int32) time.Duration {
	return time.Duration(GetIntEnv(key, defaultValue))
}
