// Package service contains the core business logic for the Flood Risk Monitoring
// and Emergency Response System (FRMS). Services coordinate between repositories,
// external clients, and other services to implement domain operations.
package service

import (
	"context"
	"fmt"
	"strings"

	"github.com/fms/fms-server/internal/client"
	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/repository"
	"github.com/fms/fms-server/internal/util"
)

// AuthService handles Firebase-based authentication.
// It verifies ID tokens issued by Firebase Auth, syncs user profiles to the
// backend database on login, manages role assignments, and registers/revokes
// FCM device tokens for push notifications.
type AuthService struct {
	userRepo     *repository.UserRepository
	endpointRepo *repository.NotificationEndpointRepository
	authClient   *client.AuthClient
}

// NewAuthService creates a new AuthService wired with the given repositories
// and Firebase auth client.
func NewAuthService(
	userRepo *repository.UserRepository,
	endpointRepo *repository.NotificationEndpointRepository,
	authClient *client.AuthClient,
) *AuthService {
	return &AuthService{
		userRepo:     userRepo,
		endpointRepo: endpointRepo,
		authClient:   authClient,
	}
}

// FirebaseAuth validates a Firebase ID token, extracts identity claims, and
// either creates a new user record or updates an existing one. It is the
// primary sign-in entry point, supporting email, phone, and social providers.
func (s *AuthService) FirebaseAuth(ctx context.Context, idToken string) (*model.User, error) {
	log := util.GetLogger()

	// Verify the Firebase ID token
	token, err := s.authClient.VerifyIDToken(ctx, idToken)
	if err != nil {
		log.Warn().Err(err).Msg("Failed to verify Firebase ID Token")
		return nil, fmt.Errorf("invalid token: %w", err)
	}

	// Extract claims from token
	claims := token.Claims
	uid := token.UID
	email, _ := claims["email"].(string)
	emailVerified, _ := claims["email_verified"].(bool)
	phone, _ := claims["phone_number"].(string)
	name, _ := claims["name"].(string)
	picture, _ := claims["picture"].(string)

	// Determine provider from token
	provider := "firebase"
	if signInProvider, ok := claims["firebase"].(map[string]any); ok {
		if p, ok := signInProvider["sign_in_provider"].(string); ok {
			provider = p
		}
	}

	identityVerified := isIdentityVerified(email, emailVerified, phone, provider)

	log.Debug().
		Str("uid", uid).
		Str("email", email).
		Bool("email_verified", emailVerified).
		Bool("identity_verified", identityVerified).
		Str("phone", phone).
		Str("provider", provider).
		Msg("Firebase token verified")

	// Try to find existing user by Firebase UID first, then by email
	var user *model.User
	user, err = s.userRepo.FindByFirebaseUID(ctx, uid)
	if err != nil && email != "" {
		// Try finding by email as fallback
		user, err = s.userRepo.FindByEmail(ctx, email)
	}

	if user == nil || err != nil {
		// User doesn't exist - create new user
		displayName := name
		if displayName == "" {
			displayName = email
			if displayName == "" {
				displayName = phone
			}
		}

		user = &model.User{
			FirebaseUID: uid,
			Email:       email,
			PhoneNumber: phone,
			DisplayName: displayName,
			PhotoURL:    picture,
			Role:        model.UserRoleUser,
			Verified:    identityVerified,
			Provider:    provider,
		}

		if err := s.userRepo.Create(ctx, user); err != nil {
			log.Error().Err(err).Str("uid", uid).Msg("Failed to create user")
			return nil, fmt.Errorf("failed to create user: %w", err)
		}

		log.Info().
			Str("user_id", user.ID).
			Str("firebase_uid", uid).
			Str("email", email).
			Msg("New user created from Firebase auth")
	} else {
		// User exists - update if needed
		needsUpdate := false

		if user.FirebaseUID == "" {
			user.FirebaseUID = uid
			needsUpdate = true
		}
		if user.Email == "" && email != "" {
			user.Email = email
			needsUpdate = true
		}
		if user.PhoneNumber == "" && phone != "" {
			user.PhoneNumber = phone
			needsUpdate = true
		}
		if !user.Verified && identityVerified {
			user.Verified = true
			needsUpdate = true
		}
		if user.PhotoURL == "" && picture != "" {
			user.PhotoURL = picture
			needsUpdate = true
		}
		if name != "" && user.DisplayName != name {
			user.DisplayName = name
			needsUpdate = true
		}

		if needsUpdate {
			if err := s.userRepo.Update(ctx, user); err != nil {
				log.Warn().Err(err).Str("user_id", user.ID).Msg("Failed to update user")
				// Don't fail auth if update fails
			}
		}

		log.Info().
			Str("user_id", user.ID).
			Str("firebase_uid", uid).
			Msg("Existing user authenticated via Firebase")
	}

	return user, nil
}

// VerifyIDToken validates a Firebase ID token and returns a claims map enriched
// with the user's role from the backend database. Used by auth middleware to
// authenticate incoming HTTP requests.
func (s *AuthService) VerifyIDToken(ctx context.Context, idToken string) (map[string]interface{}, error) {
	log := util.GetLogger()

	token, err := s.authClient.VerifyIDToken(ctx, idToken)
	if err != nil {
		log.Debug().Err(err).Msg("Failed to verify Firebase ID token")
		return nil, fmt.Errorf("invalid token: %w", err)
	}

	// Get user from database to include role
	user, err := s.userRepo.FindByFirebaseUID(ctx, token.UID)
	if err != nil {
		log.Warn().Err(err).Str("uid", token.UID).Msg("User not found in database")
		// Return basic claims even if user not in DB
		return map[string]interface{}{
			"uid":            token.UID,
			"email":          token.Claims["email"],
			"email_verified": token.Claims["email_verified"],
			"phone_number":   token.Claims["phone_number"],
		}, nil
	}

	// Return claims with user data from database
	return map[string]interface{}{
		"uid":            token.UID,
		"user_id":        user.ID,
		"email":          user.Email,
		"email_verified": user.Verified,
		"phone_number":   user.PhoneNumber,
		"display_name":   user.DisplayName,
		"role":           user.Role,
	}, nil
}

// GetUserByFirebaseUID retrieves a user by their Firebase UID.
func (s *AuthService) GetUserByFirebaseUID(ctx context.Context, uid string) (*model.User, error) {
	return s.userRepo.FindByFirebaseUID(ctx, uid)
}

// AssignRole assigns the given role to a user. This is an administrative
// operation typically restricted to admin users via RBAC middleware.
func (s *AuthService) AssignRole(ctx context.Context, userID, role string) error {
	log := util.GetLogger()

	user, err := s.userRepo.FindByID(ctx, userID)
	if err != nil {
		log.Error().Err(err).Str("user_id", userID).Msg("Failed to find user")
		return fmt.Errorf("user not found: %w", err)
	}

	user.Role = model.UserRole(role)
	if err := s.userRepo.Update(ctx, user); err != nil {
		log.Error().Err(err).Str("user_id", user.ID).Msg("Failed to update user role")
		return fmt.Errorf("failed to update role: %w", err)
	}

	log.Info().
		Str("user_id", user.ID).
		Str("role", role).
		Msg("User role assigned successfully")

	return nil
}

// RegisterDeviceToken registers (or upserts) an FCM device token associated
// with the given installation ID and platform. The token is stored as an active
// notification endpoint for subsequent push delivery.
func (s *AuthService) RegisterDeviceToken(
	ctx context.Context,
	userID,
	deviceToken,
	installationID string,
	platform model.NotificationPlatform,
	appVersion *string,
) error {
	log := util.GetLogger()

	if s.endpointRepo == nil {
		return fmt.Errorf("notification endpoint repository not configured")
	}

	if err := s.endpointRepo.UpsertActiveEndpoint(ctx, userID, deviceToken, installationID, platform, appVersion); err != nil {
		log.Error().Err(err).
			Str("user_id", userID).
			Str("platform", string(platform)).
			Str("installation_id", installationID).
			Msg("Failed to register notification endpoint")
		return fmt.Errorf("failed to register notification endpoint: %w", err)
	}

	log.Info().
		Str("user_id", userID).
		Str("platform", string(platform)).
		Str("installation_id", installationID).
		Msg("Notification endpoint registered successfully")

	return nil
}

// RegisterDeviceTokenByFirebaseUID registers a device token by first resolving
// the internal user ID from a Firebase UID, then delegating to RegisterDeviceToken.
func (s *AuthService) RegisterDeviceTokenByFirebaseUID(
	ctx context.Context,
	firebaseUID,
	deviceToken,
	installationID string,
	platform model.NotificationPlatform,
	appVersion *string,
) error {
	log := util.GetLogger()

	user, err := s.userRepo.FindByFirebaseUID(ctx, firebaseUID)
	if err != nil {
		log.Error().Err(err).Str("firebase_uid", firebaseUID).Msg("Failed to find user")
		return fmt.Errorf("user not found: %w", err)
	}

	if s.endpointRepo == nil {
		return fmt.Errorf("notification endpoint repository not configured")
	}

	if err := s.endpointRepo.UpsertActiveEndpoint(ctx, user.ID, deviceToken, installationID, platform, appVersion); err != nil {
		log.Error().Err(err).
			Str("user_id", user.ID).
			Str("firebase_uid", firebaseUID).
			Msg("Failed to register notification endpoint")
		return fmt.Errorf("failed to register notification endpoint: %w", err)
	}

	log.Info().
		Str("user_id", user.ID).
		Str("firebase_uid", firebaseUID).
		Msg("Notification endpoint registered successfully")

	return nil
}

// DeleteDeviceToken revokes the notification endpoint for the specified
// installation and platform, preventing further push delivery to that device.
func (s *AuthService) DeleteDeviceToken(
	ctx context.Context,
	userID,
	installationID string,
	platform model.NotificationPlatform,
) error {
	log := util.GetLogger()

	if s.endpointRepo == nil {
		return fmt.Errorf("notification endpoint repository not configured")
	}

	if err := s.endpointRepo.RevokeEndpointByInstallation(ctx, userID, installationID, platform); err != nil {
		log.Error().Err(err).
			Str("user_id", userID).
			Str("platform", string(platform)).
			Str("installation_id", installationID).
			Msg("Failed to revoke notification endpoint")
		return fmt.Errorf("failed to revoke notification endpoint: %w", err)
	}

	log.Info().
		Str("user_id", userID).
		Str("platform", string(platform)).
		Str("installation_id", installationID).
		Msg("Notification endpoint revoked successfully")

	return nil
}

// isIdentityVerified determines whether a user's identity should be considered
// verified based on their email verification status, phone presence, or the
// trustworthiness of their OAuth provider (Google, Facebook, Apple).
func isIdentityVerified(email string, emailVerified bool, phone string, provider string) bool {
	if emailVerified || strings.TrimSpace(phone) != "" {
		return true
	}

	if strings.TrimSpace(email) == "" {
		return false
	}

	switch strings.TrimSpace(provider) {
	case "google.com", "facebook.com", "apple.com":
		return true
	default:
		return false
	}
}
