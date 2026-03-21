package handler

import (
	"encoding/json"
	"net/http"

	"github.com/fms/fms-server/internal/util"
)

// APIResponse is the standard response format for all API endpoints
type APIResponse struct {
	Success bool   `json:"success"`
	Message string `json:"message"`
	Data    any    `json:"data,omitempty"`
}

// respondJSON writes a JSON response with the given status code
func respondJSON(w http.ResponseWriter, statusCode int, response APIResponse) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(statusCode)
	if err := json.NewEncoder(w).Encode(response); err != nil {
		log := util.GetLogger()
		// Header/status are already sent at this point; we can only log encoding
		// failure and let connection close naturally.
		log.Error().Err(err).Msg("Failed to encode JSON response")
	}
}

// respondSuccess writes a successful JSON response
func respondSuccess(w http.ResponseWriter, message string, data any) {
	respondJSON(w, http.StatusOK, APIResponse{
		Success: true,
		Message: message,
		Data:    data,
	})
}

// respondError writes an error JSON response
func respondError(w http.ResponseWriter, statusCode int, message string) {
	respondJSON(w, statusCode, APIResponse{
		Success: false,
		Message: message,
	})
}

// respondBadRequest writes a 400 Bad Request response
func respondBadRequest(w http.ResponseWriter, message string) {
	respondError(w, http.StatusBadRequest, message)
}

// respondNotFound writes a 404 Not Found response
func respondNotFound(w http.ResponseWriter, message string) {
	respondError(w, http.StatusNotFound, message)
}

// respondUnauthorized writes a 401 Unauthorized response
func respondUnauthorized(w http.ResponseWriter, message string) {
	respondError(w, http.StatusUnauthorized, message)
}

// respondInternalError writes a 500 Internal Server Error response
func respondInternalError(w http.ResponseWriter, message string) {
	respondError(w, http.StatusInternalServerError, message)
}
