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

type UserHandler struct {
	userService *service.UserService
}

func NewUserHandler(userService *service.UserService) *UserHandler {
	return &UserHandler{
		userService: userService,
	}
}

type UpdateLocationRequest struct {
	Latitude  float64 `json:"latitude"`
	Longitude float64 `json:"longitude"`
}

type UpdatePreferencesRequest struct {
	RadiusKM      float64  `json:"radius_km"`
	AlertSeverity string   `json:"alert_severity"`
	Channels      []string `json:"channels"`
}

// GetPreferences returns the authenticated user's notification preferences.
// Security: always uses the authenticated user from context.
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

// UpdateLocation updates the authenticated user's location.
// Security: always uses the authenticated user from context.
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

	// Reject impossible coordinates early so downstream geo queries remain predictable.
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

// UpdateNotifyRadius updates the authenticated user's notification radius.
// Security: always uses the authenticated user from context.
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

// UpdateNotificationChannelPreferences updates push/email channel preferences.
// Security: always uses the authenticated user from context.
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
			// Keep this as a client-correctable error (400) instead of generic server failure.
			respondBadRequest(w, err.Error())
			return
		}
		log.Error().Err(err).Str("user_id", user.ID).Msg("Failed to update notification preferences")
		respondInternalError(w, "Failed to update notification preferences")
		return
	}

	respondSuccess(w, "Notification preferences updated successfully", nil)
}

// UpdatePreferences updates the authenticated user's full preferences (radius, severity, channels).
// Security: always uses the authenticated user from context.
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
			// Full preference updates still enforce verified-email policy for email channel opt-in.
			respondBadRequest(w, err.Error())
			return
		}
		log.Error().Err(err).Str("user_id", user.ID).Msg("Failed to update preferences")
		respondInternalError(w, "Failed to update preferences")
		return
	}

	respondSuccess(w, "Preferences updated successfully", nil)
}
