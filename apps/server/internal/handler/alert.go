// Package handler provides HTTP handlers for the FRMS API.
// All handlers use a standardized JSON response format via the helpers in this file.
package handler

import (
	"net/http"

	"github.com/fms/fms-server/internal/service"
	"github.com/fms/fms-server/internal/util"
	"github.com/go-chi/chi/v5"
)

// AlertHandler handles alert lookups including recent alerts and alerts by ID.
type AlertHandler struct {
	alertService *service.AlertService
}

// NewAlertHandler creates a new AlertHandler backed by the given AlertService.
func NewAlertHandler(alertService *service.AlertService) *AlertHandler {
	return &AlertHandler{alertService}
}

// GetRecentAlerts returns the most recent alerts (up to 50).
func (h *AlertHandler) GetRecentAlerts(w http.ResponseWriter, r *http.Request) {
	log := util.GetLogger()

	log.Debug().Msg("Fetching recent alerts")

	alerts, err := h.alertService.FindAlertsRecent(r.Context(), 50)
	if err != nil {
		log.Error().Err(err).Msg("Failed to get recent alerts")
		respondInternalError(w, "Failed to get recent alerts")
		return
	}

	respondSuccess(w, "Alerts retrieved successfully", alerts)
}

// GetAlertByID returns a specific alert by its ID.
func (h *AlertHandler) GetAlertByID(w http.ResponseWriter, r *http.Request) {
	log := util.GetLogger()
	alertID := chi.URLParam(r, "alert_id")

	if alertID == "" {
		log.Warn().Msg("Alert ID missing in request")
		respondBadRequest(w, "Alert ID is required")
		return
	}

	log.Debug().Str("alert_id", alertID).Msg("Fetching alert by ID")

	alert, err := h.alertService.FindAlertByID(r.Context(), alertID)
	if err != nil {
		log.Warn().Err(err).Str("alert_id", alertID).Msg("Alert not found")
		respondNotFound(w, "Alert not found")
		return
	}

	log.Info().Str("alert_id", alertID).Str("alert_event", string(alert.Event)).Str("alert_severity", string(alert.Severity)).Str("alert_source", alert.Source).Msg("Alert retrieved successfully")

	respondSuccess(w, "Alert retrieved successfully", alert)
}
