package util

import (
	"os"
	"strconv"
	"time"
)

func GetEnv(key, defaultValue string) string {
	// Empty env vars are treated as unset so deployments can rely on one fallback path.
	if value := os.Getenv(key); value != "" {
		return value
	}
	return defaultValue
}

func GetIntEnv(key string, defaultValue int32) int32 {
	// Parsing failures intentionally fall back to defaults to keep startup resilient
	// when optional tuning values are misconfigured.
	if value := os.Getenv(key); value != "" {
		if intVal, err := strconv.Atoi(value); err == nil {
			return int32(intVal)
		}
	}
	return defaultValue
}

func GetDurationEnv(key string, defaultValue int32) time.Duration {
	// Caller controls the unit through its own conversion (e.g. *time.Second).
	return time.Duration(GetIntEnv(key, defaultValue))
}
