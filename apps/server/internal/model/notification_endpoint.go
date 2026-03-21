package model

import "time"

type NotificationPlatform string

const (
	NotificationPlatformWeb     NotificationPlatform = "web"
	NotificationPlatformAndroid NotificationPlatform = "android"
	NotificationPlatformIOS     NotificationPlatform = "ios"
)

type NotificationEndpointStatus string

const (
	NotificationEndpointStatusActive  NotificationEndpointStatus = "active"
	NotificationEndpointStatusInvalid NotificationEndpointStatus = "invalid"
	NotificationEndpointStatusRevoked NotificationEndpointStatus = "revoked"
)

type NotificationEndpoint struct {
	ID       string               `json:"id"`
	UserID   string               `json:"user_id"`
	Token    string               `json:"token"`
	Platform NotificationPlatform `json:"platform"`
	// InstallationID is stable per app install and used to deduplicate endpoint
	// upserts when push tokens rotate.
	InstallationID string `json:"installation_id"`
	// AppVersion is optional because older clients may not report build metadata.
	AppVersion      *string                    `json:"app_version,omitempty"`
	Status          NotificationEndpointStatus `json:"status"`
	FailureCount    int                        `json:"failure_count"`
	LastError       *string                    `json:"last_error,omitempty"`
	LastSeenAt      *time.Time                 `json:"last_seen_at,omitempty"`
	LastValidatedAt *time.Time                 `json:"last_validated_at,omitempty"`
	CreatedAt       time.Time                  `json:"created_at"`
	UpdatedAt       time.Time                  `json:"updated_at"`
}
