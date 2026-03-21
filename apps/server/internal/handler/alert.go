package handler

import (
	"net/http"

	"github.com/fms/fms-server/internal/service"
	"github.com/fms/fms-server/internal/util"
	"github.com/go-chi/chi/v5"
)

type AlertHandler struct {
	alertService *service.AlertService
}

func NewAlertHandler(alertService *service.AlertService) *AlertHandler {
	return &AlertHandler{alertService}
}

func (h *AlertHandler) GetRecentAlerts(w http.ResponseWriter, r *http.Request) {
	log := util.GetLogger()

	log.Debug().Msg("Fetching recent alerts")

	// Cap keeps payload predictable for dashboard polling and avoids expensive
	// wide scans when alert volume spikes.
	alerts, err := h.alertService.FindAlertsRecent(r.Context(), 50)
	if err != nil {
		log.Error().Err(err).Msg("Failed to get recent alerts")
		respondInternalError(w, "Failed to get recent alerts")
		return
	}

	respondSuccess(w, "Alerts retrieved successfully", alerts)
}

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
		// Repository maps missing rows and access denials into handler-level not-found
		// responses to avoid leaking internal alert existence patterns.
		log.Warn().Err(err).Str("alert_id", alertID).Msg("Alert not found")
		respondNotFound(w, "Alert not found")
		return
	}

	log.Info().Str("alert_id", alertID).Str("alert_event", string(alert.Event)).Str("alert_severity", string(alert.Severity)).Str("alert_source", alert.Source).Msg("Alert retrieved successfully")

	respondSuccess(w, "Alert retrieved successfully", alert)
}
