package model

import (
	"encoding/json"
	"fmt"
	"time"
)

// Emergency represents an emergency request with full lifecycle tracking.
// It progresses through a status state machine (pending → accepted → assigned
// → dispatched → resolved) and supports multi-team response assignments.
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
// A team can accept or reject the assignment, and a rejection records
// the reason for audit purposes.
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

// EmergencyEvent is an immutable audit log entry recording a state change
// or action on an emergency. Events are append-only and provide a full
// history for post-incident review.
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

// EmergencyStatus represents the current lifecycle state of an emergency.
type EmergencyStatus string

const (
	// EmergencyStatusPending indicates the request has been submitted but not yet reviewed.
	EmergencyStatusPending EmergencyStatus = "pending"
	// EmergencyStatusAccepted indicates a responder admin has acknowledged the request.
	EmergencyStatusAccepted EmergencyStatus = "accepted"
	// EmergencyStatusAssigned indicates one or more teams have been assigned.
	EmergencyStatusAssigned EmergencyStatus = "assigned"
	// EmergencyStatusDispatched indicates assigned teams are en route.
	EmergencyStatusDispatched EmergencyStatus = "dispatched"
	// EmergencyStatusResolved indicates the emergency has been fully addressed.
	EmergencyStatusResolved EmergencyStatus = "resolved"
	// EmergencyStatusExpired indicates the request was not accepted before the deadline.
	EmergencyStatusExpired EmergencyStatus = "expired"
	// EmergencyStatusCancelled indicates the request was withdrawn by the requester or an admin.
	EmergencyStatusCancelled EmergencyStatus = "cancelled"
)

// IsTerminal returns true if the status is a final state from which no further
// transitions are possible.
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

// EmergencyPriority indicates the urgency of an emergency, influencing
// notification escalation and resource allocation.
type EmergencyPriority string

const (
	// EmergencyPriorityLow is for non-urgent situations.
	EmergencyPriorityLow EmergencyPriority = "low"
	// EmergencyPriorityMedium is for situations requiring timely attention.
	EmergencyPriorityMedium EmergencyPriority = "medium"
	// EmergencyPriorityHigh is for urgent situations needing prompt response.
	EmergencyPriorityHigh EmergencyPriority = "high"
	// EmergencyPriorityCritical is for life-threatening situations requiring immediate response.
	EmergencyPriorityCritical EmergencyPriority = "critical"
)

// EmergencyType categorizes the nature of an emergency request.
type EmergencyType string

const (
	// EmergencyTypeActiveFlood is for ongoing flood events requiring rescue or evacuation.
	EmergencyTypeActiveFlood EmergencyType = "active_flood"
	// EmergencyTypeTrapped is for people trapped and unable to evacuate on their own.
	EmergencyTypeTrapped EmergencyType = "normal_trapped"
	// EmergencyTypeMedical is for medical emergencies during a flood event.
	EmergencyTypeMedical EmergencyType = "medical_support"
	// EmergencyTypeEvacuation is for planned evacuation assistance.
	EmergencyTypeEvacuation EmergencyType = "evacuation"
	// EmergencyTypeOthers is a catch-all for emergencies not covered by other types.
	EmergencyTypeOthers EmergencyType = "others"
)

var validEmergencyTypes = map[EmergencyType]bool{
	EmergencyTypeActiveFlood: true,
	EmergencyTypeTrapped:     true,
	EmergencyTypeMedical:     true,
	EmergencyTypeEvacuation:  true,
	EmergencyTypeOthers:      true,
}

// UnmarshalJSON implements json.Unmarshaler, rejecting unknown emergency types.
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

// MarshalJSON implements json.Marshaler, emitting the type as a plain string.
func (st EmergencyType) MarshalJSON() ([]byte, error) {
	return json.Marshal(st.String())
}

// String returns the string representation of the emergency type.
func (st EmergencyType) String() string {
	return string(st)
}

// --- Valid status transitions ---
// Workflow: pending -> accepted -> assigned -> dispatched -> resolved
var validTransitions = map[EmergencyStatus][]EmergencyStatus{
	EmergencyStatusPending:    {EmergencyStatusAccepted, EmergencyStatusExpired, EmergencyStatusCancelled},
	EmergencyStatusAccepted:   {EmergencyStatusAssigned, EmergencyStatusCancelled},
	EmergencyStatusAssigned:   {EmergencyStatusDispatched, EmergencyStatusCancelled},
	EmergencyStatusDispatched: {EmergencyStatusResolved, EmergencyStatusCancelled},
}

// CanTransitionTo reports whether transitioning from status s to target is
// permitted by the defined state machine. Terminal statuses (resolved, expired,
// cancelled) have no outgoing transitions and will always return false.
func (s EmergencyStatus) CanTransitionTo(target EmergencyStatus) bool {
	for _, valid := range validTransitions[s] {
		if valid == target {
			return true
		}
	}
	return false
}
