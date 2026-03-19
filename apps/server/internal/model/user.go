package model

import "time"

// User represents a system user, which may be a civilian, field responder,
// authority admin, or super admin. The Role field governs access control,
// and notification preferences control how and when the user receives alerts.
type User struct {
	ID           string   `json:"id"`
	FirebaseUID  string   `json:"firebase_uid,omitempty"`
	Email        string   `json:"email"`
	CountryCode  string   `json:"country_code"`
	PhoneNumber  string   `json:"phone_number"`
	PasswordHash string   `json:"-"`
	DisplayName  string   `json:"display_name"`
	PhotoURL     string   `json:"photo_url,omitempty"`
	DeviceTokens []string `json:"-"`
	Provider     string   `json:"provider,omitempty"`
	Verified     bool     `json:"verified"`

	// RBAC
	Role     UserRole `json:"role"`
	IsActive bool     `json:"is_active"`

	// Flattened notification preferences
	Latitude         *float64 `json:"latitude,omitempty"`
	Longitude        *float64 `json:"longitude,omitempty"`
	NotifyRadiusKm   float64  `json:"notify_radius_km"`
	MinAlertSeverity string   `json:"min_alert_severity"`
	PushEnabled      bool     `json:"push_enabled"`
	EmailEnabled     bool     `json:"email_enabled"`
	SMSEnabled       bool     `json:"sms_enabled"`

	LastLoginAt *time.Time `json:"last_login_at,omitempty"`
	CreatedAt   time.Time  `json:"created_at"`
	UpdatedAt   time.Time  `json:"updated_at"`
}

// HasRole reports whether the user's role is at or above the required level
// in the RBAC hierarchy.
func (u *User) HasRole(required UserRole) bool {
	return RoleLevel(u.Role) >= RoleLevel(required)
}

// HasAnyRole reports whether the user holds any one of the specified roles
// exactly (no hierarchy comparison).
func (u *User) HasAnyRole(roles ...UserRole) bool {
	for _, r := range roles {
		if u.Role == r {
			return true
		}
	}
	return false
}

// IsAuthority returns true if the user has responder-level access or above,
// meaning they participate in emergency coordination.
func (u *User) IsAuthority() bool {
	return u.HasRole(UserRoleResponder)
}

// UserRole represents the user's role within the RBAC hierarchy.
// Higher levels inherit the permissions of lower levels.
type UserRole string

const (
	// UserRoleUser is a civilian who can report emergencies and receive alerts.
	UserRoleUser UserRole = "user"
	// UserRoleResponder is a field responder who can accept team assignments.
	UserRoleResponder UserRole = "responder"
	// UserRoleResponderAdmin manages an authority, accepts emergencies, and assigns teams.
	UserRoleResponderAdmin UserRole = "responder_admin"
	// UserRoleAdmin is a super administrator with full system access.
	UserRoleAdmin UserRole = "admin"
)

// RoleLevel returns the numeric level for hierarchy comparison.
// Higher numbers indicate greater privilege. Unknown roles return 0.
func RoleLevel(r UserRole) int {
	switch r {
	case UserRoleAdmin:
		return 4
	case UserRoleResponderAdmin:
		return 3
	case UserRoleResponder:
		return 2
	case UserRoleUser:
		return 1
	default:
		return 0
	}
}

// ValidRoles are the roles that can be assigned to users.
var ValidRoles = map[UserRole]bool{
	UserRoleUser:           true,
	UserRoleResponder:      true,
	UserRoleResponderAdmin: true,
	UserRoleAdmin:          true,
}

// NotificationsChannels is the request body for channel preference updates.
type NotificationsChannels struct {
	EmailEnabled bool `json:"email_enabled"`
	PushEnabled  bool `json:"push_enabled"`
}

// NotificationPreference is the response DTO for user notification preference
// queries, combining identity, delivery channels, and alert routing preferences.
type NotificationPreference struct {
	UserID        string                `json:"user_id,omitempty"`
	DisplayName   string                `json:"display_name"`
	Email         string                `json:"email,omitempty"`
	EmailVerified bool                  `json:"email_verified"`
	Notifications NotificationsChannels `json:"notifications"`
	AlertSeverity AlertSeverity         `json:"alert_severity"`
	NotifyRadius  float64               `json:"notify_radius"`
}
