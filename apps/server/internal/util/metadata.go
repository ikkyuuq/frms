// Package util provides shared helper functions and common infrastructure.
//
// This file contains safe type-extraction helpers for metadata stored as
// map[string]any. These functions handle the numeric type ambiguity that arises
// from JSON unmarshaling (where all numbers become float64) and Firestore
// deserialization (where int64 is common).
package util

import "fmt"

// GetFloat64 safely extracts a float64 value from a metadata map. Supports
// float64, float32, int, int64, and string representations. Returns
// defaultValue if the key is missing, the map is nil, or the type is unrecognized.
func GetFloat64(metadata map[string]any, key string, defaultValue float64) float64 {
	if metadata == nil {
		return defaultValue
	}

	value, ok := metadata[key]
	if !ok {
		return defaultValue
	}

	switch v := value.(type) {
	case float64:
		return v
	case float32:
		return float64(v)
	case int:
		return float64(v)
	case int64:
		return float64(v)
	case string:
		// Try parsing string
		var parsed float64
		if _, err := fmt.Sscanf(v, "%f", &parsed); err == nil {
			return parsed
		}
		return defaultValue
	default:
		return defaultValue
	}
}

// GetString safely extracts a string value from a metadata map. If the value
// is not a string, it uses fmt.Sprintf for a best-effort conversion. Returns
// defaultValue if the key is missing or the map is nil.
func GetString(metadata map[string]any, key string, defaultValue string) string {
	if metadata == nil {
		return defaultValue
	}

	value, ok := metadata[key]
	if !ok {
		return defaultValue
	}

	if str, ok := value.(string); ok {
		return str
	}

	return fmt.Sprintf("%v", value)
}

// GetInt safely extracts an int value from a metadata map. Supports int,
// int64, float64, and float32 (truncating floats). Returns defaultValue if the
// key is missing, the map is nil, or the type is unrecognized.
func GetInt(metadata map[string]any, key string, defaultValue int) int {
	if metadata == nil {
		return defaultValue
	}

	value, ok := metadata[key]
	if !ok {
		return defaultValue
	}

	switch v := value.(type) {
	case int:
		return v
	case int64:
		return int(v)
	case float64:
		return int(v)
	case float32:
		return int(v)
	default:
		return defaultValue
	}
}
