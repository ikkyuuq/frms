package model

import "time"

// NotificationPlatform identifies the client platform that registered the
// push notification token.
type NotificationPlatform string

const (
	// NotificationPlatformWeb indicates a browser-based client.
	NotificationPlatformWeb NotificationPlatform = "web"
	// NotificationPlatformAndroid indicates an Android mobile client.
	NotificationPlatformAndroid NotificationPlatform = "android"
	// NotificationPlatformIOS indicates an iOS mobile client.
	NotificationPlatformIOS NotificationPlatform = "ios"
)

// NotificationEndpointStatus represents the current validity of a device token.
type NotificationEndpointStatus string

const (
	// NotificationEndpointStatusActive indicates the token is valid and can receive notifications.
	NotificationEndpointStatusActive NotificationEndpointStatus = "active"
	// NotificationEndpointStatusInvalid indicates the token was rejected by the push provider.
	NotificationEndpointStatusInvalid NotificationEndpointStatus = "invalid"
	// NotificationEndpointStatusRevoked indicates the user or platform revoked the token.
	NotificationEndpointStatusRevoked NotificationEndpointStatus = "revoked"
)

// NotificationEndpoint represents a registered FCM device token for a user.
// Each endpoint is tied to a specific device installation and platform.
// The system increments FailureCount on delivery errors and marks endpoints
// as invalid/revoked when the provider rejects the token.
type NotificationEndpoint struct {
	ID              string                     `json:"id"`
	UserID          string                     `json:"user_id"`
	Token           string                     `json:"token"`
	Platform        NotificationPlatform       `json:"platform"`
	InstallationID  string                     `json:"installation_id"`
	AppVersion      *string                    `json:"app_version,omitempty"`
	Status          NotificationEndpointStatus `json:"status"`
	FailureCount    int                        `json:"failure_count"`
	LastError       *string                    `json:"last_error,omitempty"`
	LastSeenAt      *time.Time                 `json:"last_seen_at,omitempty"`
	LastValidatedAt *time.Time                 `json:"last_validated_at,omitempty"`
	CreatedAt       time.Time                  `json:"created_at"`
	UpdatedAt       time.Time                  `json:"updated_at"`
}
