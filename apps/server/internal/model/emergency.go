package model

import (
	"encoding/json"
	"fmt"
	"time"
)

// Emergency represents an emergency with full lifecycle tracking.
type Emergency struct {
	ID             string            `json:"id"`
	RequesterID    string            `json:"requester_id"`
	RequesterName  *string           `json:"requester_name,omitempty"`
	RequesterPhone *string           `json:"requester_phone,omitempty"`
	RequesterCode  *string           `json:"requester_country_code,omitempty"`
	AlertID        *string           `json:"alert_id,omitempty"`
	EmergencyType  EmergencyType     `json:"type"`
	Priority       EmergencyPriority `json:"priority"`
	NumberOfPeople int               `json:"number_of_people"`
	Location       *Location         `json:"location"`
	Message        string            `json:"message"`
	Status         EmergencyStatus   `json:"status"`

	// Authority Assignment
	AuthorityID   *string `json:"authority_id,omitempty"`
	AuthorityName *string `json:"authority_name,omitempty"` // Populated via JOIN

	// Acceptance (by responder admin)
	AcceptedByUser *string    `json:"accepted_by_user,omitempty"`
	AcceptedAt     *time.Time `json:"accepted_at,omitempty"`

	// Assignment tracking (when first team was assigned)
	AssignedByUser *string    `json:"assigned_by_user,omitempty"`
	AssignedAt     *time.Time `json:"assigned_at,omitempty"`

	// Dispatch and resolution
	DispatchedAt    *time.Time `json:"dispatched_at,omitempty"`
	ResolvedAt      *time.Time `json:"resolved_at,omitempty"`
	ResolutionNotes *string    `json:"resolution_notes,omitempty"`

	// Timestamps
	CreatedAt time.Time `json:"created_at"`
	UpdatedAt time.Time `json:"updated_at"`
	ExpiresAt time.Time `json:"expires_at"`

	// Multi-team assignments (populated separately)
	TeamAssignments []TeamAssignment `json:"team_assignments,omitempty"`

	// Populated via JOINs (not stored)
	Events []EmergencyEvent `json:"events,omitempty"`
}

// TeamAssignment represents a single team assigned to an emergency.
type TeamAssignment struct {
	ID              string     `json:"id"`
	EmergencyID     string     `json:"emergency_id"`
	TeamID          string     `json:"team_id"`
	TeamName        string     `json:"team_name,omitempty"` // Populated via JOIN
	Status          string     `json:"status"`              // pending, accepted, rejected
	AssignedBy      *string    `json:"assigned_by,omitempty"`
	AssignedAt      time.Time  `json:"assigned_at"`
	AcceptedBy      *string    `json:"accepted_by,omitempty"`
	AcceptedAt      *time.Time `json:"accepted_at,omitempty"`
	RejectedAt      *time.Time `json:"rejected_at,omitempty"`
	RejectionReason *string    `json:"rejection_reason,omitempty"`
}

// EmergencyEvent is an immutable audit log entry for an emergency.
type EmergencyEvent struct {
	ID          string         `json:"id"`
	EmergencyID string         `json:"emergency_id"`
	ActorID     *string        `json:"actor_id,omitempty"`
	EventType   string         `json:"event_type"`
	OldStatus   *string        `json:"old_status,omitempty"`
	NewStatus   *string        `json:"new_status,omitempty"`
	Metadata    map[string]any `json:"metadata,omitempty"`
	CreatedAt   time.Time      `json:"created_at"`
}

// --- Status ---

type EmergencyStatus string

const (
	EmergencyStatusPending    EmergencyStatus = "pending"
	EmergencyStatusAccepted   EmergencyStatus = "accepted"
	EmergencyStatusAssigned   EmergencyStatus = "assigned"
	EmergencyStatusDispatched EmergencyStatus = "dispatched"
	EmergencyStatusResolved   EmergencyStatus = "resolved"
	EmergencyStatusExpired    EmergencyStatus = "expired"
	EmergencyStatusCancelled  EmergencyStatus = "cancelled"
)

// IsTerminal returns true if the status is a final state.
func (s EmergencyStatus) IsTerminal() bool {
	return s == EmergencyStatusResolved || s == EmergencyStatusExpired || s == EmergencyStatusCancelled
}

// validStatuses contains all known emergency statuses.
var validStatuses = map[EmergencyStatus]bool{
	EmergencyStatusPending:    true,
	EmergencyStatusAccepted:   true,
	EmergencyStatusAssigned:   true,
	EmergencyStatusDispatched: true,
	EmergencyStatusResolved:   true,
	EmergencyStatusExpired:    true,
	EmergencyStatusCancelled:  true,
}

// IsValid returns true if the status is a recognized value.
func (s EmergencyStatus) IsValid() bool {
	return validStatuses[s]
}

// --- Priority ---

type EmergencyPriority string

const (
	EmergencyPriorityLow      EmergencyPriority = "low"
	EmergencyPriorityMedium   EmergencyPriority = "medium"
	EmergencyPriorityHigh     EmergencyPriority = "high"
	EmergencyPriorityCritical EmergencyPriority = "critical"
)

// --- Type ---

type EmergencyType string

const (
	EmergencyTypeActiveFlood EmergencyType = "active_flood"
	EmergencyTypeTrapped     EmergencyType = "normal_trapped"
	EmergencyTypeMedical     EmergencyType = "medical_support"
	EmergencyTypeEvacuation  EmergencyType = "evacuation"
	EmergencyTypeOthers      EmergencyType = "others"
)

var validEmergencyTypes = map[EmergencyType]bool{
	EmergencyTypeActiveFlood: true,
	EmergencyTypeTrapped:     true,
	EmergencyTypeMedical:     true,
	EmergencyTypeEvacuation:  true,
	EmergencyTypeOthers:      true,
}

func (st *EmergencyType) UnmarshalJSON(data []byte) error {
	var s string
	if err := json.Unmarshal(data, &s); err != nil {
		return err
	}

	if !validEmergencyTypes[EmergencyType(s)] {
		return fmt.Errorf("invalid emergency type: %s", s)
	}

	*st = EmergencyType(s)
	return nil
}

func (st EmergencyType) MarshalJSON() ([]byte, error) {
	return json.Marshal(st.String())
}

func (st EmergencyType) String() string {
	return string(st)
}

// --- Valid status transitions ---
// Workflow: pending -> accepted -> assigned -> dispatched -> resolved
var validTransitions = map[EmergencyStatus][]EmergencyStatus{
	// Terminal states are intentionally omitted so any attempt to move out of
	// resolved/expired/cancelled is rejected by default.
	EmergencyStatusPending:    {EmergencyStatusAccepted, EmergencyStatusExpired, EmergencyStatusCancelled},
	EmergencyStatusAccepted:   {EmergencyStatusAssigned, EmergencyStatusCancelled},
	EmergencyStatusAssigned:   {EmergencyStatusDispatched, EmergencyStatusCancelled},
	EmergencyStatusDispatched: {EmergencyStatusResolved, EmergencyStatusCancelled},
}

// CanTransitionTo checks if a status transition is valid.
func (s EmergencyStatus) CanTransitionTo(target EmergencyStatus) bool {
	// Unknown current statuses and terminal states both resolve to no entries in
	// validTransitions, which intentionally makes this deny-by-default.
	for _, valid := range validTransitions[s] {
		if valid == target {
			return true
		}
	}
	return false
}
