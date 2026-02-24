package handler

import (
	"encoding/json"
	"net/http"

	"github.com/fms/fms-server/internal/middleware"
	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/service"
	"github.com/go-chi/chi/v5"
)

type TeamHandler struct {
	teamService *service.TeamService
}

func NewTeamHandler(teamService *service.TeamService) *TeamHandler {
	return &TeamHandler{teamService: teamService}
}

// --- Team CRUD ---

func (h *TeamHandler) CreateTeam(w http.ResponseWriter, r *http.Request) {
	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	var req struct {
		Name         string  `json:"name"`
		Description  string  `json:"description"`
		ContactEmail string  `json:"contact_email"`
		ContactPhone string  `json:"contact_phone"`
		AuthorityID  *string `json:"authority_id,omitempty"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		respondBadRequest(w, "Invalid request body")
		return
	}
	if req.Name == "" {
		respondBadRequest(w, "name is required")
		return
	}

	team := &model.Team{
		Name:         req.Name,
		Description:  req.Description,
		ContactEmail: req.ContactEmail,
		ContactPhone: req.ContactPhone,
		IsActive:     true,
	}

	// Set authority_id based on user role
	if user.Role == model.UserRoleSuperAdmin {
		// Super admin can specify authority_id or create unassigned team
		team.AuthorityID = req.AuthorityID
	} else if user.Role == model.UserRoleAdminAuthority {
		// Admin authority must create team under their authority
		// Fetch their authority and auto-assign
		authority, err := h.teamService.GetAuthorityByAdminUser(r.Context(), user.ID)
		if err != nil {
			respondInternalError(w, "Failed to verify admin authority")
			return
		}
		if authority == nil {
			respondError(w, http.StatusForbidden, "You must be assigned to an authority to create teams")
			return
		}
		team.AuthorityID = &authority.ID
	} else {
		respondError(w, http.StatusForbidden, "Insufficient permissions to create teams")
		return
	}

	if err := h.teamService.CreateTeam(r.Context(), user.ID, team); err != nil {
		respondInternalError(w, "Failed to create team")
		return
	}

	respondJSON(w, http.StatusCreated, APIResponse{Success: true, Message: "Team created", Data: team})
}

func (h *TeamHandler) ListTeams(w http.ResponseWriter, r *http.Request) {
	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	var teams []model.Team
	var err error

	if user.Role == model.UserRoleSuperAdmin {
		// Super admin sees all teams
		teams, err = h.teamService.ListTeams(r.Context(), true)
	} else if user.Role == model.UserRoleAdminAuthority {
		// Admin authority sees only teams under their authority
		authority, authErr := h.teamService.GetAuthorityByAdminUser(r.Context(), user.ID)
		if authErr != nil {
			respondInternalError(w, "Failed to verify admin authority")
			return
		}
		if authority == nil {
			// Admin not assigned to any authority, return empty list
			respondSuccess(w, "Teams retrieved", []model.Team{})
			return
		}
		teams, err = h.teamService.GetTeamsByAuthority(r.Context(), authority.ID)
	} else {
		// Other users see teams they're members of
		teams, err = h.teamService.GetTeamsByUser(r.Context(), user.ID)
	}

	if err != nil {
		respondInternalError(w, "Failed to list teams")
		return
	}

	respondSuccess(w, "Teams retrieved", teams)
}

func (h *TeamHandler) GetTeam(w http.ResponseWriter, r *http.Request) {
	teamID := chi.URLParam(r, "id")
	if teamID == "" {
		respondBadRequest(w, "Team ID is required")
		return
	}

	team, err := h.teamService.GetTeam(r.Context(), teamID)
	if err != nil {
		respondNotFound(w, "Team not found")
		return
	}

	respondSuccess(w, "Team retrieved", team)
}

func (h *TeamHandler) UpdateTeam(w http.ResponseWriter, r *http.Request) {
	teamID := chi.URLParam(r, "id")
	if teamID == "" {
		respondBadRequest(w, "Team ID is required")
		return
	}

	existing, err := h.teamService.GetTeam(r.Context(), teamID)
	if err != nil {
		respondNotFound(w, "Team not found")
		return
	}

	var req struct {
		Name         *string `json:"name"`
		Description  *string `json:"description"`
		ContactEmail *string `json:"contact_email"`
		ContactPhone *string `json:"contact_phone"`
		IsActive     *bool   `json:"is_active"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		respondBadRequest(w, "Invalid request body")
		return
	}

	if req.Name != nil {
		existing.Name = *req.Name
	}
	if req.Description != nil {
		existing.Description = *req.Description
	}
	if req.ContactEmail != nil {
		existing.ContactEmail = *req.ContactEmail
	}
	if req.ContactPhone != nil {
		existing.ContactPhone = *req.ContactPhone
	}
	if req.IsActive != nil {
		existing.IsActive = *req.IsActive
	}

	if err := h.teamService.UpdateTeam(r.Context(), existing); err != nil {
		respondInternalError(w, "Failed to update team")
		return
	}

	respondSuccess(w, "Team updated", existing)
}

func (h *TeamHandler) DeleteTeam(w http.ResponseWriter, r *http.Request) {
	teamID := chi.URLParam(r, "id")
	if teamID == "" {
		respondBadRequest(w, "Team ID is required")
		return
	}

	if err := h.teamService.DeleteTeam(r.Context(), teamID); err != nil {
		respondInternalError(w, "Failed to delete team")
		return
	}

	respondSuccess(w, "Team deleted", nil)
}

// --- Team Members ---

func (h *TeamHandler) AddMember(w http.ResponseWriter, r *http.Request) {
	teamID := chi.URLParam(r, "id")
	if teamID == "" {
		respondBadRequest(w, "Team ID is required")
		return
	}

	var req struct {
		UserID string               `json:"user_id"`
		Role   model.TeamMemberRole `json:"role"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil || req.UserID == "" {
		respondBadRequest(w, "user_id is required")
		return
	}
	if req.Role == "" {
		req.Role = model.TeamMemberRoleMember
	}

	member := &model.TeamMember{
		TeamID: teamID,
		UserID: req.UserID,
		Role:   req.Role,
	}

	if err := h.teamService.AddMember(r.Context(), member); err != nil {
		respondInternalError(w, "Failed to add member")
		return
	}

	respondJSON(w, http.StatusCreated, APIResponse{Success: true, Message: "Member added", Data: member})
}

func (h *TeamHandler) UpdateMember(w http.ResponseWriter, r *http.Request) {
	teamID := chi.URLParam(r, "id")
	userID := chi.URLParam(r, "user_id")
	if teamID == "" || userID == "" {
		respondBadRequest(w, "Team ID and User ID are required")
		return
	}

	var req struct {
		Role model.TeamMemberRole `json:"role"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil || req.Role == "" {
		respondBadRequest(w, "role is required")
		return
	}

	if err := h.teamService.UpdateMemberRole(r.Context(), teamID, userID, req.Role); err != nil {
		respondInternalError(w, "Failed to update member role")
		return
	}

	respondSuccess(w, "Member role updated", nil)
}

func (h *TeamHandler) RemoveMember(w http.ResponseWriter, r *http.Request) {
	teamID := chi.URLParam(r, "id")
	userID := chi.URLParam(r, "user_id")
	if teamID == "" || userID == "" {
		respondBadRequest(w, "Team ID and User ID are required")
		return
	}

	if err := h.teamService.RemoveMember(r.Context(), teamID, userID); err != nil {
		respondInternalError(w, "Failed to remove member")
		return
	}

	respondSuccess(w, "Member removed", nil)
}

func (h *TeamHandler) GetMembers(w http.ResponseWriter, r *http.Request) {
	teamID := chi.URLParam(r, "id")
	if teamID == "" {
		respondBadRequest(w, "Team ID is required")
		return
	}

	members, err := h.teamService.GetMembers(r.Context(), teamID)
	if err != nil {
		respondInternalError(w, "Failed to get members")
		return
	}

	respondSuccess(w, "Members retrieved", members)
}

// GetMyTeams returns teams the authenticated user belongs to.
func (h *TeamHandler) GetMyTeams(w http.ResponseWriter, r *http.Request) {
	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	teams, err := h.teamService.GetTeamsByUser(r.Context(), user.ID)
	if err != nil {
		respondInternalError(w, "Failed to get teams")
		return
	}

	respondSuccess(w, "Teams retrieved", teams)
}
