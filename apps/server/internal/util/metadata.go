package util

import "fmt"

// GetFloat64 safely extracts a float64 from metadata map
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
		// String fallback supports metadata coming from JSON-decoded dynamic payloads.
		var parsed float64
		if _, err := fmt.Sscanf(v, "%f", &parsed); err == nil {
			return parsed
		}
		return defaultValue
	default:
		return defaultValue
	}
}

// GetString safely extracts a string from metadata map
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

// GetInt safely extracts an int from metadata map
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
		// Metadata numbers often arrive as float64 after JSON decoding.
		return int(v)
	case float32:
		return int(v)
	default:
		return defaultValue
	}
}
