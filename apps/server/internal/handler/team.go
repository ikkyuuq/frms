// Package handler provides HTTP handlers for the FRMS API.
// All handlers use a standardized JSON response format via the helpers in this file.
package handler

import (
	"encoding/json"
	"net/http"
	"strings"

	"github.com/fms/fms-server/internal/middleware"
	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/service"
	"github.com/go-chi/chi/v5"
)

// TeamHandler handles CRUD operations for response teams and team member management.
type TeamHandler struct {
	teamService *service.TeamService
}

// NewTeamHandler creates a new TeamHandler backed by the given TeamService.
func NewTeamHandler(teamService *service.TeamService) *TeamHandler {
	return &TeamHandler{teamService: teamService}
}

// CreateTeam creates a new response team under the given authority.
// Requires responder_admin or admin role. Responder admins are restricted to
// authorities they manage.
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

	if user.Role != model.UserRoleAdmin && user.Role != model.UserRoleResponderAdmin {
		respondError(w, http.StatusForbidden, "Insufficient permissions to create teams")
		return
	}

	if req.AuthorityID == nil || *req.AuthorityID == "" {
		respondBadRequest(w, "authority_id is required")
		return
	}

	team.AuthorityID = req.AuthorityID

	if user.Role == model.UserRoleResponderAdmin {
		authorities, err := h.teamService.GetAuthoritiesByAdminUser(r.Context(), user.ID)
		if err != nil {
			respondInternalError(w, "Failed to verify responder admin authorities")
			return
		}

		canUseAuthority := false
		for _, authority := range authorities {
			if authority.ID == *req.AuthorityID {
				canUseAuthority = true
				break
			}
		}

		if !canUseAuthority {
			respondError(w, http.StatusForbidden, "You can only create teams for authorities you manage")
			return
		}
	}

	if err := h.teamService.CreateTeam(r.Context(), user.ID, team); err != nil {
		if strings.HasPrefix(err.Error(), "permission denied") {
			respondError(w, http.StatusForbidden, err.Error())
			return
		}
		respondBadRequest(w, err.Error())
		return
	}

	respondJSON(w, http.StatusCreated, APIResponse{Success: true, Message: "Team created", Data: team})
}

// ListTeams returns teams visible to the authenticated user.
// Admin sees all teams, responder_admin sees their managed teams, others see membership teams.
func (h *TeamHandler) ListTeams(w http.ResponseWriter, r *http.Request) {
	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	var teams []model.Team
	var err error

	if user.Role == model.UserRoleAdmin {
		// Super admin sees all teams
		teams, err = h.teamService.ListTeams(r.Context(), true)
	} else if user.Role == model.UserRoleResponderAdmin {
		teams, err = h.teamService.GetTeamsByAdminUser(r.Context(), user.ID)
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

// GetTeam returns a specific team by its ID.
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

// UpdateTeam updates a team's details. Accepts partial updates via pointer fields.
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

// DeleteTeam deletes a team by its ID.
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

// AddMember adds a user to a team with the specified role.
// Defaults to "member" role if none is provided.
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

// UpdateMember updates a team member's role.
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

// RemoveMember removes a user from a team.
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

// GetMembers returns all members of a team.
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

// GetMyTeams returns teams the authenticated user is a member of.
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
