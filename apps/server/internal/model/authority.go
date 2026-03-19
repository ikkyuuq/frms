package model

import "time"

// Authority represents a command center or administrative unit responsible for
// coordinating emergency response within a geographic area. Super admins create
// authorities and assign responder_admin users to manage them. Each authority
// can have multiple response teams under it.
type Authority struct {
	ID               string    `json:"id"`
	Name             string    `json:"name"`
	Description      string    `json:"description,omitempty"`
	AdminUserID      *string   `json:"admin_user_id,omitempty"` // The responder_admin user managing this authority
	CenterLatitude   *float64  `json:"center_latitude,omitempty"`
	CenterLongitude  *float64  `json:"center_longitude,omitempty"`
	ResponseRadiusKm float64   `json:"response_radius_km"`
	ContactEmail     string    `json:"contact_email,omitempty"`
	ContactPhone     string    `json:"contact_phone,omitempty"`
	IsActive         bool      `json:"is_active"`
	TeamCount        int       `json:"team_count,omitempty"` // computed
	CreatedAt        time.Time `json:"created_at"`
	UpdatedAt        time.Time `json:"updated_at"`
}

// AuthorityWithAdmin extends Authority with the resolved admin user details,
// populated via JOIN when the admin identity is needed for display.
type AuthorityWithAdmin struct {
	Authority
	Admin *User `json:"admin,omitempty"`
}

// EmergencyAuthorityAssignment records the mapping between an emergency and
// the authority currently responsible for coordinating its response. Only one
// assignment per emergency is active at a time (IsActive = true).
type EmergencyAuthorityAssignment struct {
	ID          string    `json:"id"`
	EmergencyID string    `json:"emergency_id"`
	AuthorityID string    `json:"authority_id"`
	AssignedBy  *string   `json:"assigned_by,omitempty"`
	AssignedAt  time.Time `json:"assigned_at"`
	IsActive    bool      `json:"is_active"`
}
