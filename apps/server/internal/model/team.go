package model

import "time"

// Team represents a response team under an Authority.
// Teams belong to an Authority and have members (lead/member) who respond to emergencies.
// The authority decides which team is assigned to emergency requests.
type Team struct {
	ID           string          `json:"id"`
	AuthorityID  *string         `json:"authority_id,omitempty"` // The authority this team belongs to
	Name         string          `json:"name"`
	Description  string          `json:"description,omitempty"`
	ContactEmail string          `json:"contact_email,omitempty"`
	ContactPhone string          `json:"contact_phone,omitempty"`
	IsActive     bool            `json:"is_active"`
	MemberCount  int             `json:"member_count,omitempty"` // computed, not stored
	MyRole       *TeamMemberRole `json:"my_role,omitempty"`      // Current user's role in this team (when fetched via user context)
	CreatedAt    time.Time       `json:"created_at"`
	UpdatedAt    time.Time       `json:"updated_at"`
}

type TeamMember struct {
	ID       string         `json:"id"`
	TeamID   string         `json:"team_id"`
	UserID   string         `json:"user_id"`
	Role     TeamMemberRole `json:"role"`
	IsActive bool           `json:"is_active"`
	JoinedAt time.Time      `json:"joined_at"`
	// Populated from JOIN
	User *User `json:"user,omitempty"`
}

type TeamMemberRole string

const (
	TeamMemberRoleMember TeamMemberRole = "member" // Can view emergencies assigned to team
	TeamMemberRoleLead   TeamMemberRole = "lead"   // Can resolve emergencies assigned to team
)

// ValidTeamMemberRoles returns valid team member roles
func ValidTeamMemberRoles() []TeamMemberRole {
	return []TeamMemberRole{TeamMemberRoleMember, TeamMemberRoleLead}
}

// TeamWithMembers is used for detail views.
type TeamWithMembers struct {
	Team
	Members []TeamMember `json:"members"`
}
