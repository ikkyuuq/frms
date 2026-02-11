package util

import (
	"os"
	"strconv"
	"time"
)

func GetEnv(key, defaultValue string) string {
	if value := os.Getenv(key); value != "" {
		return value
	}
	return defaultValue
}

func GetIntEnv(key string, defaultValue int32) int32 {
	if value := os.Getenv(key); value != "" {
		if intVal, err := strconv.Atoi(value); err == nil {
			return int32(intVal)
		}
	}
	return defaultValue
}

func GetDurationEnv(key string, defaultValue int32) time.Duration {
	return time.Duration(GetIntEnv(key, defaultValue))
}
