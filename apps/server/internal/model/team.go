package model

import "time"

// Team represents a response team operating under an Authority. Teams are the
// unit of assignment for emergency dispatch — the authority's admin selects
// which team(s) respond to an emergency request.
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

// TeamMember represents a user's membership in a response team. The Role
// field determines the member's permissions within the team.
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

// TeamMemberRole defines the privilege level of a team member.
type TeamMemberRole string

const (
	// TeamMemberRoleMember can view emergencies assigned to the team.
	TeamMemberRoleMember TeamMemberRole = "member"
	// TeamMemberRoleLead can view and resolve emergencies assigned to the team.
	TeamMemberRoleLead TeamMemberRole = "lead"
)

// ValidTeamMemberRoles returns the list of all assignable team member roles.
func ValidTeamMemberRoles() []TeamMemberRole {
	return []TeamMemberRole{TeamMemberRoleMember, TeamMemberRoleLead}
}

// TeamWithMembers extends Team with its resolved member list, used for
// detail views where the full roster is needed.
type TeamWithMembers struct {
	Team
	Members []TeamMember `json:"members"`
}
