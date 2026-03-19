// Package handler provides HTTP handlers for the FRMS API.
// All handlers use a standardized JSON response format via the helpers in this file.
package handler

import (
	"encoding/json"
	"net/http"

	"github.com/fms/fms-server/internal/middleware"
	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/service"
	"github.com/fms/fms-server/internal/util"
	"github.com/go-chi/chi/v5"
)

// AuthHandler handles authentication, device token management, and role assignment.
type AuthHandler struct {
	authService *service.AuthService
}

// NewAuthHandler creates a new AuthHandler backed by the given AuthService.
func NewAuthHandler(authService *service.AuthService) *AuthHandler {
	return &AuthHandler{authService: authService}
}

// FirebaseAuth authenticates a user by exchanging a Firebase ID token.
// On success, it returns the user profile including role and device tokens.
func (h *AuthHandler) FirebaseAuth(w http.ResponseWriter, r *http.Request) {
	log := util.GetLogger()

	var req struct {
		IDToken string `json:"id_token"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		respondBadRequest(w, "Invalid request body")
		return
	}
	if req.IDToken == "" {
		respondBadRequest(w, "id_token is required")
		return
	}

	user, err := h.authService.FirebaseAuth(r.Context(), req.IDToken)
	if err != nil {
		log.Warn().Err(err).Msg("Firebase authentication failed")
		respondError(w, http.StatusUnauthorized, "Authentication failed")
		return
	}

	log.Info().
		Str("user_id", user.ID).
		Str("firebase_uid", user.FirebaseUID).
		Msg("User authenticated via Firebase")

	respondSuccess(w, "Authentication successful", user)
}

// GetMe returns the currently authenticated user's full profile from the request context.
func (h *AuthHandler) GetMe(w http.ResponseWriter, r *http.Request) {
	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}
	respondSuccess(w, "User info retrieved", user)
}

// AssignRole assigns a system role to the specified user.
// Requires admin privileges. Valid roles are: user, responder, responder_admin, admin.
func (h *AuthHandler) AssignRole(w http.ResponseWriter, r *http.Request) {
	log := util.GetLogger()

	userID := chi.URLParam(r, "id")
	if userID == "" {
		respondBadRequest(w, "User ID is required")
		return
	}

	var req struct {
		Role string `json:"role"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		respondBadRequest(w, "Invalid request body")
		return
	}
	if req.Role == "" {
		respondBadRequest(w, "role is required")
		return
	}

	// Validate against new role system
	if !model.ValidRoles[model.UserRole(req.Role)] {
		respondBadRequest(w, "Invalid role. Must be: user, responder, responder_admin, or admin")
		return
	}

	if err := h.authService.AssignRole(r.Context(), userID, req.Role); err != nil {
		log.Error().Err(err).Str("user_id", userID).Str("role", req.Role).Msg("Failed to assign role")
		respondInternalError(w, "Failed to assign role")
		return
	}

	log.Info().Str("user_id", userID).Str("role", req.Role).Msg("Role assigned")
	respondSuccess(w, "Role assigned successfully", nil)
}

// RegisterDeviceToken registers or updates a push notification device token
// for the authenticated user's installation. Supported platforms: web, android, ios.
func (h *AuthHandler) RegisterDeviceToken(w http.ResponseWriter, r *http.Request) {
	log := util.GetLogger()

	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	var req struct {
		Token          string                     `json:"token"`
		InstallationID string                     `json:"installation_id"`
		Platform       model.NotificationPlatform `json:"platform"`
		AppVersion     *string                    `json:"app_version,omitempty"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		respondBadRequest(w, "Invalid request body")
		return
	}
	if req.Token == "" {
		respondBadRequest(w, "token is required")
		return
	}
	if req.InstallationID == "" {
		respondBadRequest(w, "installation_id is required")
		return
	}
	if !isSupportedNotificationPlatform(req.Platform) {
		respondBadRequest(w, "platform must be one of: web, android, ios")
		return
	}

	if err := h.authService.RegisterDeviceToken(
		r.Context(),
		user.ID,
		req.Token,
		req.InstallationID,
		req.Platform,
		req.AppVersion,
	); err != nil {
		log.Error().Err(err).Msg("Failed to register notification endpoint")
		respondInternalError(w, "Failed to register notification endpoint")
		return
	}

	respondSuccess(w, "Notification endpoint registered successfully", nil)
}

// DeleteDeviceToken revokes a push notification device token for the authenticated
// user's installation. Typically called during logout.
func (h *AuthHandler) DeleteDeviceToken(w http.ResponseWriter, r *http.Request) {
	log := util.GetLogger()

	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	var req struct {
		InstallationID string                     `json:"installation_id"`
		Platform       model.NotificationPlatform `json:"platform"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		respondBadRequest(w, "Invalid request body")
		return
	}
	if req.InstallationID == "" {
		respondBadRequest(w, "installation_id is required")
		return
	}
	if !isSupportedNotificationPlatform(req.Platform) {
		respondBadRequest(w, "platform must be one of: web, android, ios")
		return
	}

	if err := h.authService.DeleteDeviceToken(r.Context(), user.ID, req.InstallationID, req.Platform); err != nil {
		log.Error().Err(err).Msg("Failed to revoke notification endpoint")
		respondInternalError(w, "Failed to revoke notification endpoint")
		return
	}

	respondSuccess(w, "Notification endpoint revoked successfully", nil)
}

// isSupportedNotificationPlatform reports whether platform is a recognized notification platform.
func isSupportedNotificationPlatform(platform model.NotificationPlatform) bool {
	switch platform {
	case model.NotificationPlatformWeb, model.NotificationPlatformAndroid, model.NotificationPlatformIOS:
		return true
	default:
		return false
	}
}
