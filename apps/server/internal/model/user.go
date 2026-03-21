package model

import "time"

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

// HasRole checks if the user has the given role or higher in the hierarchy.
func (u *User) HasRole(required UserRole) bool {
	// Hierarchical comparison lets handlers ask for the minimum privilege level
	// without duplicating role lists in every authorization check.
	return RoleLevel(u.Role) >= RoleLevel(required)
}

// HasAnyRole checks if the user has any of the given roles.
func (u *User) HasAnyRole(roles ...UserRole) bool {
	for _, r := range roles {
		if u.Role == r {
			return true
		}
	}
	return false
}

// IsAuthority returns true if user is responder or above.
func (u *User) IsAuthority() bool {
	return u.HasRole(UserRoleResponder)
}

type UserRole string

const (
	UserRoleUser           UserRole = "user"
	UserRoleResponder      UserRole = "responder"
	UserRoleResponderAdmin UserRole = "responder_admin"
	UserRoleAdmin          UserRole = "admin"
)

// RoleLevel returns the numeric level for hierarchy comparison.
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
		// Unknown roles are treated as least-privileged so access checks fail safe.
		return 0
	}
}

// ValidRoles are the roles that can be assigned.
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

// NotificationPreference is the response for user preference queries.
type NotificationPreference struct {
	UserID        string                `json:"user_id,omitempty"`
	DisplayName   string                `json:"display_name"`
	Email         string                `json:"email,omitempty"`
	EmailVerified bool                  `json:"email_verified"`
	Notifications NotificationsChannels `json:"notifications"`
	AlertSeverity AlertSeverity         `json:"alert_severity"`
	NotifyRadius  float64               `json:"notify_radius"`
}
