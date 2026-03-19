// Package handler provides HTTP handlers for the FRMS API.
// All handlers use a standardized JSON response format via the helpers in this file.
package handler

import (
	"encoding/json"
	"errors"
	"net/http"

	"github.com/fms/fms-server/internal/middleware"
	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/service"
	"github.com/fms/fms-server/internal/util"
)

// UserHandler handles user preferences, location updates, and notification settings.
type UserHandler struct {
	userService *service.UserService
}

// NewUserHandler creates a new UserHandler backed by the given UserService.
func NewUserHandler(userService *service.UserService) *UserHandler {
	return &UserHandler{
		userService: userService,
	}
}

// UpdateLocationRequest is the request body for updating a user's geographic location.
type UpdateLocationRequest struct {
	Latitude  float64 `json:"latitude"`
	Longitude float64 `json:"longitude"`
}

// UpdatePreferencesRequest is the request body for updating a user's notification preferences.
type UpdatePreferencesRequest struct {
	RadiusKM      float64  `json:"radius_km"`
	AlertSeverity string   `json:"alert_severity"`
	Channels      []string `json:"channels"`
}

// GetPreferences returns the authenticated user's notification preferences.
func (h *UserHandler) GetPreferences(w http.ResponseWriter, r *http.Request) {
	log := util.GetLogger()

	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	log.Debug().Str("firebase_uid", user.FirebaseUID).Msg("Fetching user preferences by Firebase UID")

	pref, err := h.userService.GetUserPreferences(r.Context(), user.FirebaseUID)
	if err != nil {
		log.Warn().Err(err).Str("firebase_uid", user.FirebaseUID).Msg("User preferences not found")
		respondNotFound(w, "User preferences not found")
		return
	}

	respondSuccess(w, "Retrieving user preferences successfully", pref)
}

// UpdateLocation updates the authenticated user's geographic location.
// Validates that latitude is [-90, 90] and longitude is [-180, 180].
func (h *UserHandler) UpdateLocation(w http.ResponseWriter, r *http.Request) {
	log := util.GetLogger()

	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	var req UpdateLocationRequest
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		log.Error().Err(err).Msg("Failed to decode update location request")
		respondBadRequest(w, "Invalid request body")
		return
	}

	// Validate coordinates
	if req.Latitude < -90 || req.Latitude > 90 {
		respondBadRequest(w, "Invalid latitude: must be between -90 and 90")
		return
	}
	if req.Longitude < -180 || req.Longitude > 180 {
		respondBadRequest(w, "Invalid longitude: must be between -180 and 180")
		return
	}

	if err := h.userService.UpdateLocation(r.Context(), user.ID, req.Latitude, req.Longitude); err != nil {
		log.Error().Err(err).Str("user_id", user.ID).Msg("Failed to update location")
		respondInternalError(w, "Failed to update location")
		return
	}

	respondSuccess(w, "Location updated successfully", nil)
}

// UpdateNotifyRadius updates the authenticated user's notification radius preference.
func (h *UserHandler) UpdateNotifyRadius(w http.ResponseWriter, r *http.Request) {
	log := util.GetLogger()

	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	var req struct {
		NotifyRadius float64 `json:"notify_radius"`
	}

	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		log.Error().Err(err).Msg("Failed to decode update notify radius request")
		respondBadRequest(w, "Invalid request body")
		return
	}

	if err := h.userService.UpdateNotifyRadiusPreferences(r.Context(), user.ID, req.NotifyRadius); err != nil {
		log.Error().Err(err).Str("user_id", user.ID).Msg("Failed to update preferences")
		respondInternalError(w, "Failed to update preferences")
		return
	}

	respondSuccess(w, "Preferences updated successfully", nil)
}

// UpdateNotificationChannelPreferences updates the authenticated user's push
// and email notification channel preferences. Email requires a verified email address.
func (h *UserHandler) UpdateNotificationChannelPreferences(w http.ResponseWriter, r *http.Request) {
	log := util.GetLogger()

	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	var req model.NotificationsChannels

	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		log.Error().Err(err).Msg("Failed to decode update notification preferences request")
		respondBadRequest(w, "Invalid request body")
		return
	}

	if err := h.userService.UpdateNotificationChannelPreferences(r.Context(), user.ID, req.PushEnabled, req.EmailEnabled); err != nil {
		if errors.Is(err, service.ErrEmailNotificationsRequireVerifiedEmail) {
			respondBadRequest(w, err.Error())
			return
		}
		log.Error().Err(err).Str("user_id", user.ID).Msg("Failed to update notification preferences")
		respondInternalError(w, "Failed to update notification preferences")
		return
	}

	respondSuccess(w, "Notification preferences updated successfully", nil)
}

// UpdatePreferences updates the authenticated user's full set of preferences
// including notification radius, alert severity threshold, and channels.
func (h *UserHandler) UpdatePreferences(w http.ResponseWriter, r *http.Request) {
	log := util.GetLogger()

	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	var req UpdatePreferencesRequest
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		log.Error().Err(err).Msg("Failed to decode update preferences request")
		respondBadRequest(w, "Invalid request body")
		return
	}

	if err := h.userService.UpdatePreferences(r.Context(), user.ID, req.RadiusKM, req.AlertSeverity, req.Channels); err != nil {
		if errors.Is(err, service.ErrEmailNotificationsRequireVerifiedEmail) {
			respondBadRequest(w, err.Error())
			return
		}
		log.Error().Err(err).Str("user_id", user.ID).Msg("Failed to update preferences")
		respondInternalError(w, "Failed to update preferences")
		return
	}

	respondSuccess(w, "Preferences updated successfully", nil)
}
