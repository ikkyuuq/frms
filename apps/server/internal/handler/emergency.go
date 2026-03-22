package handler

import (
	"context"
	"encoding/json"
	"net/http"
	"time"

	"github.com/fms/fms-server/internal/middleware"
	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/service"
	"github.com/fms/fms-server/internal/util"
	"github.com/go-chi/chi/v5"
)

type EmergencyHandler struct {
	emergencyService *service.EmergencyService
	userService      *service.UserService
}

const emergencyTriggerMaxDuration = 45 * time.Second

func NewEmergencyHandler(emergencyService *service.EmergencyService, userService *service.UserService) *EmergencyHandler {
	return &EmergencyHandler{emergencyService: emergencyService, userService: userService}
}

// --- User endpoints (any authenticated user) ---

// TriggerEmergency creates a new emergency request.
// Identity always from auth context.
func (h *EmergencyHandler) TriggerEmergency(w http.ResponseWriter, r *http.Request) {
	log := util.GetLogger()
	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	var req struct {
		EmergencyType  model.EmergencyType `json:"type"`
		NumberOfPeople int                 `json:"number_of_people"`
		Message        string              `json:"message"`
		Location       model.Location      `json:"location"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		respondBadRequest(w, "Invalid request body")
		return
	}

	if req.Location.Latitude < -90 || req.Location.Latitude > 90 {
		respondBadRequest(w, "Invalid latitude: must be between -90 and 90")
		return
	}
	if req.Location.Longitude < -180 || req.Location.Longitude > 180 {
		respondBadRequest(w, "Invalid longitude: must be between -180 and 180")
		return
	}
	if req.NumberOfPeople < 1 {
		respondBadRequest(w, "Number of people must be at least 1")
		return
	}

	triggerCtx, cancel := context.WithTimeout(context.WithoutCancel(r.Context()), emergencyTriggerMaxDuration)
	defer cancel()

	if err := h.emergencyService.TriggerEmergency(triggerCtx, user.FirebaseUID, user.ID, req.Message, req.EmergencyType, req.NumberOfPeople, req.Location); err != nil {
		log.Error().Err(err).Str("user_id", user.ID).Msg("Failed to trigger emergency")
		respondBadRequest(w, err.Error())
		return
	}

	log.Info().Str("user_id", user.ID).Msg("Emergency triggered")
	respondSuccess(w, "Emergency triggered successfully", nil)
}

// GetMyEmergency returns the authenticated user's recent active emergency.
func (h *EmergencyHandler) GetMyEmergency(w http.ResponseWriter, r *http.Request) {
	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	emergency, err := h.emergencyService.FindRecentByUser(r.Context(), user.FirebaseUID, 30)
	if err != nil {
		respondInternalError(w, "Failed to get emergency")
		return
	}
	if emergency == nil {
		respondNotFound(w, "No active emergency found")
		return
	}

	respondSuccess(w, "Retrieved emergency", emergency)
}

// CancelEmergency cancels the authenticated user's pending emergency.
func (h *EmergencyHandler) CancelEmergency(w http.ResponseWriter, r *http.Request) {
	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	if err := h.emergencyService.CancelEmergency(r.Context(), user.FirebaseUID); err != nil {
		respondBadRequest(w, err.Error())
		return
	}

	respondSuccess(w, "Emergency cancelled", nil)
}

// --- List endpoints (all authenticated users can see nearby emergencies) ---

// GetNearbyEmergency returns emergencies visible to the authenticated user.
// responder users can only see emergencies assigned to their teams.
// responder_admin+ can see all emergencies.
func (h *EmergencyHandler) GetNearbyEmergency(w http.ResponseWriter, r *http.Request) {
	log := util.GetLogger()
	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	log.Debug().
		Str("user_id", user.ID).
		Str("role", string(user.Role)).
		Msg("[API DEBUG] GetNearbyEmergency called")

	emergencies, err := h.emergencyService.FindForUser(r.Context(), user)
	if err != nil {
		log.Error().Err(err).Str("user_id", user.ID).Msg("[API DEBUG] FindForUser failed")
		respondInternalError(w, "Failed to get nearby emergencies")
		return
	}

	log.Debug().
		Str("user_id", user.ID).
		Int("count", len(emergencies)).
		Msg("[API DEBUG] FindForUser returned emergencies")

	for i, e := range emergencies {
		log.Debug().
			Int("index", i).
			Str("emergency_id", e.ID).
			Str("status", string(e.Status)).
			Int("team_assignments", len(e.TeamAssignments)).
			Msg("[API DEBUG] Emergency details")
	}

	if emergencies == nil {
		respondSuccess(w, "No nearby emergencies found", []model.Emergency{})
		return
	}

	respondSuccess(w, "Retrieved nearby emergencies", emergencies)
}

// GetEmergencyByID returns a single emergency with event log.
// responder users can only view if their team is assigned to the emergency.
func (h *EmergencyHandler) GetEmergencyByID(w http.ResponseWriter, r *http.Request) {
	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	emergencyID := chi.URLParam(r, "emergency_id")
	if emergencyID == "" {
		respondBadRequest(w, "Emergency ID is required")
		return
	}

	// Use FindByIDWithNames to include authority and team names for display
	emergency, err := h.emergencyService.FindByIDWithNames(r.Context(), emergencyID)
	if err != nil {
		respondNotFound(w, "Emergency not found")
		return
	}

	// Check visibility for responder users
	if !h.emergencyService.CanUserViewEmergency(r.Context(), user, emergency) {
		respondError(w, http.StatusForbidden, "You don't have permission to view this emergency")
		return
	}

	if user.IsAuthority() || user.ID == emergency.RequesterID {
		requester, err := h.userService.FindByID(r.Context(), emergency.RequesterID)
		if err == nil && requester != nil {
			if requester.DisplayName != "" {
				emergency.RequesterName = &requester.DisplayName
			}
			if requester.PhoneNumber != "" {
				emergency.RequesterPhone = &requester.PhoneNumber
			}
			if requester.CountryCode != "" {
				emergency.RequesterCode = &requester.CountryCode
			}
		}
	}

	respondSuccess(w, "Retrieved emergency", emergency)
}

// --- Authority endpoints (require authority role via middleware) ---

// AcceptEmergency accepts a pending emergency. Requires authority+ role.
// Can accept on behalf of authority (with authority_id) or as team member (with team_id).
func (h *EmergencyHandler) AcceptEmergency(w http.ResponseWriter, r *http.Request) {
	log := util.GetLogger()
	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	emergencyID := chi.URLParam(r, "emergency_id")
	if emergencyID == "" {
		respondBadRequest(w, "Emergency ID is required")
		return
	}

	var req struct {
		AuthorityID *string `json:"authority_id,omitempty"`
	}
	// Body is optional
	json.NewDecoder(r.Body).Decode(&req)

	if req.AuthorityID == nil || *req.AuthorityID == "" {
		respondBadRequest(w, "authority_id is required")
		return
	}
	if !user.HasRole(model.UserRoleResponderAdmin) {
		respondError(w, http.StatusForbidden, "Only responder admin can accept on behalf of authority")
		return
	}
	if err := h.emergencyService.AcceptEmergencyForAuthority(r.Context(), emergencyID, user.ID, *req.AuthorityID); err != nil {
		log.Error().Err(err).Str("emergency_id", emergencyID).Msg("Failed to accept for authority")
		respondBadRequest(w, err.Error())
		return
	}
	respondSuccess(w, "Emergency accepted for authority", nil)
}

// CancelAuthorityAcceptance allows an responder admin to cancel their acceptance
// and return the emergency to pending state for other authorities.
func (h *EmergencyHandler) CancelAuthorityAcceptance(w http.ResponseWriter, r *http.Request) {
	log := util.GetLogger()
	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	if !user.HasRole(model.UserRoleResponderAdmin) {
		respondError(w, http.StatusForbidden, "Only responder admin can cancel acceptance")
		return
	}

	emergencyID := chi.URLParam(r, "emergency_id")
	if emergencyID == "" {
		respondBadRequest(w, "Emergency ID is required")
		return
	}

	if err := h.emergencyService.CancelAuthorityAcceptance(r.Context(), emergencyID, user.ID); err != nil {
		log.Error().Err(err).Str("emergency_id", emergencyID).Msg("Failed to cancel authority acceptance")
		respondBadRequest(w, err.Error())
		return
	}

	respondSuccess(w, "Authority acceptance cancelled, emergency is now pending", nil)
}

// AssignEmergency assigns an entire team to respond. Requires responder_admin+ role.
// All team members will be notified and can view the emergency, but only team leads can act on it.
func (h *EmergencyHandler) AssignEmergency(w http.ResponseWriter, r *http.Request) {
	log := util.GetLogger()
	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	emergencyID := chi.URLParam(r, "emergency_id")
	if emergencyID == "" {
		respondBadRequest(w, "Emergency ID is required")
		return
	}

	var req struct {
		TeamID string `json:"team_id"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil || req.TeamID == "" {
		respondBadRequest(w, "team_id is required")
		return
	}

	if err := h.emergencyService.AssignEmergencyToTeam(r.Context(), emergencyID, req.TeamID, user.ID); err != nil {
		log.Error().Err(err).Str("emergency_id", emergencyID).Msg("Failed to assign team")
		respondBadRequest(w, err.Error())
		return
	}

	respondSuccess(w, "Emergency assigned to team", nil)
}

// UpdateEmergencyStatus updates lifecycle status.
// Requires authority+ role.
func (h *EmergencyHandler) UpdateEmergencyStatus(w http.ResponseWriter, r *http.Request) {
	log := util.GetLogger()
	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	emergencyID := chi.URLParam(r, "emergency_id")
	if emergencyID == "" {
		respondBadRequest(w, "Emergency ID is required")
		return
	}

	emergency, err := h.emergencyService.FindByID(r.Context(), emergencyID)
	if err != nil {
		respondNotFound(w, "Emergency not found")
		return
	}

	// Team-level authorization is enforced against current assignment, not just role,
	// so users cannot act on emergencies outside their team's scope.
	if !h.emergencyService.CanUserActOnEmergency(r.Context(), user, emergency) {
		respondError(w, http.StatusForbidden, "Only team leads can update emergency status")
		return
	}

	var req struct {
		Status string `json:"status"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil || req.Status == "" {
		respondBadRequest(w, "status is required")
		return
	}

	newStatus := model.EmergencyStatus(req.Status)
	if !newStatus.IsValid() {
		respondBadRequest(w, "invalid status value")
		return
	}
	if err := h.emergencyService.UpdateStatus(r.Context(), emergencyID, user.ID, newStatus); err != nil {
		log.Error().Err(err).Str("emergency_id", emergencyID).Msg("Failed to update status")
		respondBadRequest(w, err.Error())
		return
	}

	respondSuccess(w, "Emergency status updated", nil)
}

// ResolveEmergency resolves an emergency with notes. Requires authority+ role.
// Only team leads can resolve emergencies assigned to their team.
func (h *EmergencyHandler) ResolveEmergency(w http.ResponseWriter, r *http.Request) {
	log := util.GetLogger()
	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	emergencyID := chi.URLParam(r, "emergency_id")
	if emergencyID == "" {
		respondBadRequest(w, "Emergency ID is required")
		return
	}

	emergency, err := h.emergencyService.FindByID(r.Context(), emergencyID)
	if err != nil {
		respondNotFound(w, "Emergency not found")
		return
	}

	// Reuse the same policy gate as status updates to keep "who can act" consistent.
	if !h.emergencyService.CanUserActOnEmergency(r.Context(), user, emergency) {
		respondError(w, http.StatusForbidden, "Only team leads can resolve emergencies")
		return
	}

	var req struct {
		Notes string `json:"notes"`
	}
	// Notes are optional during resolution; decode errors are ignored intentionally
	// to preserve backward compatibility with older clients that send empty bodies.
	json.NewDecoder(r.Body).Decode(&req)

	if err := h.emergencyService.ResolveEmergency(r.Context(), emergencyID, user.ID, req.Notes); err != nil {
		log.Error().Err(err).Str("emergency_id", emergencyID).Msg("Failed to resolve")
		respondBadRequest(w, err.Error())
		return
	}

	respondSuccess(w, "Emergency resolved", nil)
}

// AcceptByTeam allows a team lead to accept their team's assignment.
func (h *EmergencyHandler) AcceptByTeam(w http.ResponseWriter, r *http.Request) {
	log := util.GetLogger()
	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	emergencyID := chi.URLParam(r, "emergency_id")
	if emergencyID == "" {
		respondBadRequest(w, "Emergency ID is required")
		return
	}

	var req struct {
		TeamID string `json:"team_id"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil || req.TeamID == "" {
		respondBadRequest(w, "team_id is required")
		return
	}

	if err := h.emergencyService.AcceptByTeam(r.Context(), emergencyID, req.TeamID, user.ID); err != nil {
		log.Error().Err(err).Str("emergency_id", emergencyID).Msg("Failed to accept by team")
		respondBadRequest(w, err.Error())
		return
	}

	respondSuccess(w, "Emergency accepted by team", nil)
}

// RejectByTeam allows a team lead to reject their team's assignment.
func (h *EmergencyHandler) RejectByTeam(w http.ResponseWriter, r *http.Request) {
	log := util.GetLogger()
	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	emergencyID := chi.URLParam(r, "emergency_id")
	if emergencyID == "" {
		respondBadRequest(w, "Emergency ID is required")
		return
	}

	var req struct {
		TeamID string `json:"team_id"`
		Reason string `json:"reason"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil || req.Reason == "" || req.TeamID == "" {
		respondBadRequest(w, "team_id and reason are required")
		return
	}

	if err := h.emergencyService.RejectByTeam(r.Context(), emergencyID, req.TeamID, user.ID, req.Reason); err != nil {
		log.Error().Err(err).Str("emergency_id", emergencyID).Msg("Failed to reject by team")
		respondBadRequest(w, err.Error())
		return
	}

	respondSuccess(w, "Emergency rejected by team", nil)
}

// AddEmergencyNote adds a note to the emergency event log. Requires authority+ role.
func (h *EmergencyHandler) AddEmergencyNote(w http.ResponseWriter, r *http.Request) {
	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	emergencyID := chi.URLParam(r, "emergency_id")
	if emergencyID == "" {
		respondBadRequest(w, "Emergency ID is required")
		return
	}

	var req struct {
		Note string `json:"note"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil || req.Note == "" {
		respondBadRequest(w, "note is required")
		return
	}

	// NOTE: service error is currently ignored here; keep behavior unchanged,
	// but this should ideally return an explicit failure response.
	h.emergencyService.AddNote(r.Context(), emergencyID, user.ID, req.Note)
	respondSuccess(w, "Note added", nil)
}

// GetDashboard returns aggregated emergency stats. Requires responder_admin+ role.
func (h *EmergencyHandler) GetDashboard(w http.ResponseWriter, r *http.Request) {
	stats, err := h.emergencyService.GetDashboardStats(r.Context())
	if err != nil {
		respondInternalError(w, "Failed to get dashboard stats")
		return
	}

	respondSuccess(w, "Dashboard stats retrieved", stats)
}
