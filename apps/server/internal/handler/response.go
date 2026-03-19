// Package handler provides HTTP handlers for the FRMS API.
// All handlers use a standardized JSON response format via the helpers in this file.
package handler

import (
	"encoding/json"
	"net/http"

	"github.com/fms/fms-server/internal/util"
)

// APIResponse is the standard JSON envelope returned by every API endpoint.
type APIResponse struct {
	Success bool   `json:"success"`
	Message string `json:"message"`
	Data    any    `json:"data,omitempty"`
}

// respondJSON writes response as JSON with the given HTTP status code.
func respondJSON(w http.ResponseWriter, statusCode int, response APIResponse) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(statusCode)
	if err := json.NewEncoder(w).Encode(response); err != nil {
		log := util.GetLogger()
		log.Error().Err(err).Msg("Failed to encode JSON response")
	}
}

// respondSuccess writes a 200 OK JSON response with the given message and data payload.
func respondSuccess(w http.ResponseWriter, message string, data any) {
	respondJSON(w, http.StatusOK, APIResponse{
		Success: true,
		Message: message,
		Data:    data,
	})
}

// respondError writes a JSON error response with the given status code.
func respondError(w http.ResponseWriter, statusCode int, message string) {
	respondJSON(w, statusCode, APIResponse{
		Success: false,
		Message: message,
	})
}

// respondBadRequest writes a 400 Bad Request JSON response.
func respondBadRequest(w http.ResponseWriter, message string) {
	respondError(w, http.StatusBadRequest, message)
}

// respondNotFound writes a 404 Not Found JSON response.
func respondNotFound(w http.ResponseWriter, message string) {
	respondError(w, http.StatusNotFound, message)
}

// respondUnauthorized writes a 401 Unauthorized JSON response.
func respondUnauthorized(w http.ResponseWriter, message string) {
	respondError(w, http.StatusUnauthorized, message)
}

// respondInternalError writes a 500 Internal Server Error JSON response.
func respondInternalError(w http.ResponseWriter, message string) {
	respondError(w, http.StatusInternalServerError, message)
}
