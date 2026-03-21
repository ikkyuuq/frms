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

type AuthorityHandler struct {
	authorityService *service.AuthorityService
}

func NewAuthorityHandler(authorityService *service.AuthorityService) *AuthorityHandler {
	return &AuthorityHandler{authorityService}
}

// CreateAuthority creates a new authority. Requires admin.
func (h *AuthorityHandler) CreateAuthority(w http.ResponseWriter, r *http.Request) {
	log := util.GetLogger()
	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	// Only admin can create authorities
	if user.Role != model.UserRoleAdmin {
		respondError(w, http.StatusForbidden, "Only admin can create authorities")
		return
	}

	var req struct {
		Name             string   `json:"name"`
		Description      string   `json:"description"`
		AdminUserID      *string  `json:"admin_user_id,omitempty"`
		CenterLatitude   *float64 `json:"center_latitude,omitempty"`
		CenterLongitude  *float64 `json:"center_longitude,omitempty"`
		ResponseRadiusKm float64  `json:"response_radius_km"`
		ContactEmail     string   `json:"contact_email"`
		ContactPhone     string   `json:"contact_phone"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		respondBadRequest(w, "Invalid request body")
		return
	}

	if req.Name == "" {
		respondBadRequest(w, "Name is required")
		return
	}

	authority := &model.Authority{
		Name:             req.Name,
		Description:      req.Description,
		AdminUserID:      req.AdminUserID,
		CenterLatitude:   req.CenterLatitude,
		CenterLongitude:  req.CenterLongitude,
		ResponseRadiusKm: req.ResponseRadiusKm,
		ContactEmail:     req.ContactEmail,
		ContactPhone:     req.ContactPhone,
		IsActive:         true,
	}

	if err := h.authorityService.CreateAuthority(r.Context(), user.ID, authority); err != nil {
		log.Error().Err(err).Msg("Failed to create authority")
		respondBadRequest(w, err.Error())
		return
	}

	respondSuccess(w, "Authority created", authority)
}

// ListAuthorities returns all authorities. Available to admin.
func (h *AuthorityHandler) ListAuthorities(w http.ResponseWriter, r *http.Request) {
	authorities, err := h.authorityService.ListAuthorities(r.Context(), false)
	if err != nil {
		respondInternalError(w, "Failed to list authorities")
		return
	}
	respondSuccess(w, "Authorities retrieved", authorities)
}

// GetAuthority returns a specific authority. Available to admin or the authority's admin.
func (h *AuthorityHandler) GetAuthority(w http.ResponseWriter, r *http.Request) {
	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	authorityID := chi.URLParam(r, "id")
	if authorityID == "" {
		respondBadRequest(w, "Authority ID is required")
		return
	}

	authority, err := h.authorityService.GetAuthority(r.Context(), authorityID)
	if err != nil {
		respondNotFound(w, "Authority not found")
		return
	}

	// Check permissions: admin or the authority's admin can view
	if user.Role != model.UserRoleAdmin {
		if authority.AdminUserID == nil || *authority.AdminUserID != user.ID {
			// Responder admins are isolated to their own authority to avoid
			// cross-authority data exposure.
			respondError(w, http.StatusForbidden, "You don't have permission to view this authority")
			return
		}
	}

	respondSuccess(w, "Authority retrieved", authority)
}

// UpdateAuthority updates an authority. Available to admin or the authority's admin.
func (h *AuthorityHandler) UpdateAuthority(w http.ResponseWriter, r *http.Request) {
	log := util.GetLogger()
	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	authorityID := chi.URLParam(r, "id")
	if authorityID == "" {
		respondBadRequest(w, "Authority ID is required")
		return
	}

	// Check permissions
	if user.Role != model.UserRoleAdmin {
		isAdmin, err := h.authorityService.IsAdminOfAuthority(r.Context(), user.ID, authorityID)
		if err != nil || !isAdmin {
			respondError(w, http.StatusForbidden, "You don't have permission to update this authority")
			return
		}
	}

	authority, err := h.authorityService.GetAuthority(r.Context(), authorityID)
	if err != nil {
		respondNotFound(w, "Authority not found")
		return
	}

	var req struct {
		Name             string   `json:"name"`
		Description      string   `json:"description"`
		AdminUserID      *string  `json:"admin_user_id"`
		CenterLatitude   *float64 `json:"center_latitude"`
		CenterLongitude  *float64 `json:"center_longitude"`
		ResponseRadiusKm float64  `json:"response_radius_km"`
		ContactEmail     string   `json:"contact_email"`
		ContactPhone     string   `json:"contact_phone"`
		IsActive         bool     `json:"is_active"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		respondBadRequest(w, "Invalid request body")
		return
	}

	authority.Name = req.Name
	// Update uses full replacement payload from admin UI; omitted fields are
	// intentionally reset by client defaults.
	authority.Description = req.Description
	authority.AdminUserID = req.AdminUserID
	authority.CenterLatitude = req.CenterLatitude
	authority.CenterLongitude = req.CenterLongitude
	authority.ResponseRadiusKm = req.ResponseRadiusKm
	authority.ContactEmail = req.ContactEmail
	authority.ContactPhone = req.ContactPhone
	authority.IsActive = req.IsActive

	if err := h.authorityService.UpdateAuthority(r.Context(), authority); err != nil {
		log.Error().Err(err).Msg("Failed to update authority")
		respondBadRequest(w, err.Error())
		return
	}

	respondSuccess(w, "Authority updated", authority)
}

// DeleteAuthority deletes an authority. Only admin can delete.
func (h *AuthorityHandler) DeleteAuthority(w http.ResponseWriter, r *http.Request) {
	log := util.GetLogger()
	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	if user.Role != model.UserRoleAdmin {
		respondError(w, http.StatusForbidden, "Only admin can delete authorities")
		return
	}

	authorityID := chi.URLParam(r, "id")
	if authorityID == "" {
		respondBadRequest(w, "Authority ID is required")
		return
	}

	if err := h.authorityService.DeleteAuthority(r.Context(), authorityID); err != nil {
		log.Error().Err(err).Msg("Failed to delete authority")
		respondInternalError(w, "Failed to delete authority")
		return
	}

	respondSuccess(w, "Authority deleted", nil)
}

// AssignAdmin assigns an admin to an authority. Only admin.
func (h *AuthorityHandler) AssignAdmin(w http.ResponseWriter, r *http.Request) {
	log := util.GetLogger()
	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	if user.Role != model.UserRoleAdmin {
		respondError(w, http.StatusForbidden, "Only admin can assign responder admins")
		return
	}

	authorityID := chi.URLParam(r, "id")
	if authorityID == "" {
		respondBadRequest(w, "Authority ID is required")
		return
	}

	var req struct {
		AdminUserID string `json:"admin_user_id"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil || req.AdminUserID == "" {
		respondBadRequest(w, "admin_user_id is required")
		return
	}

	if err := h.authorityService.AssignAdmin(r.Context(), authorityID, req.AdminUserID); err != nil {
		log.Error().Err(err).Msg("Failed to assign admin")
		respondBadRequest(w, err.Error())
		return
	}

	respondSuccess(w, "Admin assigned to authority", nil)
}

// RemoveAdmin removes the admin from an authority. Only admin.
func (h *AuthorityHandler) RemoveAdmin(w http.ResponseWriter, r *http.Request) {
	log := util.GetLogger()
	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	if user.Role != model.UserRoleAdmin {
		respondError(w, http.StatusForbidden, "Only admin can remove responder admins")
		return
	}

	authorityID := chi.URLParam(r, "id")
	if authorityID == "" {
		respondBadRequest(w, "Authority ID is required")
		return
	}

	if err := h.authorityService.RemoveAdmin(r.Context(), authorityID); err != nil {
		log.Error().Err(err).Msg("Failed to remove admin")
		respondBadRequest(w, err.Error())
		return
	}

	respondSuccess(w, "Admin removed from authority", nil)
}

// GetMyAuthority returns the authority managed by the authenticated admin.
func (h *AuthorityHandler) GetMyAuthority(w http.ResponseWriter, r *http.Request) {
	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	// NOTE: HasRole(responder_admin) also matches super-admin due to role
	// hierarchy; this endpoint therefore serves both admin tiers.
	if !user.HasRole(model.UserRoleResponderAdmin) {
		respondError(w, http.StatusForbidden, "Only responder admins can view their authority")
		return
	}

	authority, err := h.authorityService.GetAuthorityByAdmin(r.Context(), user.ID)
	if err != nil {
		respondInternalError(w, "Failed to get authority")
		return
	}
	if authority == nil {
		respondNotFound(w, "You are not assigned to any authority")
		return
	}

	respondSuccess(w, "Authority retrieved", authority)
}

// GetMyAuthorities returns all authorities managed by the authenticated admin.
func (h *AuthorityHandler) GetMyAuthorities(w http.ResponseWriter, r *http.Request) {
	user := middleware.UserFromContext(r.Context())
	if user == nil {
		respondError(w, http.StatusUnauthorized, "Unauthorized")
		return
	}

	if !user.HasRole(model.UserRoleResponderAdmin) {
		// Role hierarchy means global admins are also permitted here.
		respondError(w, http.StatusForbidden, "Only responder admins can view their authorities")
		return
	}

	authorities, err := h.authorityService.GetAuthoritiesByAdmin(r.Context(), user.ID)
	if err != nil {
		respondInternalError(w, "Failed to get authorities")
		return
	}

	respondSuccess(w, "Authorities retrieved", authorities)
}
