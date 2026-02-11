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

type AuthHandler struct {
	authService *service.AuthService
}

func NewAuthHandler(authService *service.AuthService) *AuthHandler {
	return &AuthHandler{authService: authService}
}

// FirebaseAuth handles authentication via Firebase ID token.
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

// GetMe returns the current authenticated user's full profile.
// Uses the new *model.User from context.
func (h *AuthHandler) GetMe(w http.ResponseWriter, r *http.Request) {
	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}
	respondSuccess(w, "User info retrieved", user)
}

// AssignRole assigns a role to a user (super_admin only).
// Uses the new 4-tier role system.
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
		respondBadRequest(w, "Invalid role. Must be: user, member_authority, admin_authority, or super_admin")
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

// RegisterDeviceToken registers an FCM device token for the authenticated user.
func (h *AuthHandler) RegisterDeviceToken(w http.ResponseWriter, r *http.Request) {
	log := util.GetLogger()

	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	var req struct {
		DeviceToken string `json:"device_token"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		respondBadRequest(w, "Invalid request body")
		return
	}
	if req.DeviceToken == "" {
		respondBadRequest(w, "device_token is required")
		return
	}

	if err := h.authService.RegisterDeviceToken(r.Context(), user.ID, req.DeviceToken); err != nil {
		log.Error().Err(err).Msg("Failed to register device token")
		respondInternalError(w, "Failed to register device token")
		return
	}

	respondSuccess(w, "Device token registered successfully", nil)
}

// DeleteDeviceToken removes the FCM device token for the authenticated user (called on logout).
func (h *AuthHandler) DeleteDeviceToken(w http.ResponseWriter, r *http.Request) {
	log := util.GetLogger()

	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	if err := h.authService.DeleteDeviceToken(r.Context(), user.ID); err != nil {
		log.Error().Err(err).Msg("Failed to delete device token")
		respondInternalError(w, "Failed to delete device token")
		return
	}

	respondSuccess(w, "Device token deleted successfully", nil)
}
