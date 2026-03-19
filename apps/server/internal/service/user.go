package service

import (
	"context"
	"errors"
	"strings"

	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/repository"
	"github.com/fms/fms-server/internal/util"
)

// ErrEmailNotificationsRequireVerifiedEmail is returned when a user attempts to
// enable email notifications without a verified email address on file.
var ErrEmailNotificationsRequireVerifiedEmail = errors.New("email notifications require a verified email address")

// UserService manages user profiles, geographic location, and notification
// preferences. It backs the user-facing HTTP API as well as internal lookups
// performed by the alert and notification subsystems.
type UserService struct {
	userRepo *repository.UserRepository
}

// NewUserService creates a new UserService backed by the given repository.
func NewUserService(userRepo *repository.UserRepository) *UserService {
	return &UserService{
		userRepo: userRepo,
	}
}

// GetUserInRadius returns all users whose last reported location falls within
// the given radius (in kilometres) of the specified point. Used by the alert
// dispatcher to geo-target flood and rain notifications.
func (s *UserService) GetUserInRadius(ctx context.Context, location *model.Location, radius float64) ([]*model.User, error) {
	log := util.GetLogger()

	users, err := s.userRepo.FindInRadius(ctx, location, radius)
	if err != nil {
		log.Error().Err(err).Float64("lat", location.Latitude).Float64("lon", location.Longitude).Float64("radius", radius).Msg("Failed to get users in radius")
		return nil, err
	}
	return users, nil
}

// FindByID returns a user by their internal ID.
func (s *UserService) FindByID(ctx context.Context, id string) (*model.User, error) {
	return s.userRepo.FindByID(ctx, id)
}

// FindByRole returns all users with the given role.
func (s *UserService) FindByRole(ctx context.Context, role string) ([]*model.User, error) {
	return s.userRepo.FindByRole(ctx, role)
}

// GetUserPreferences returns the notification preferences for the user identified
// by Firebase UID. If the user lacks a verified email, email notifications are
// silently disabled in the returned preference.
func (s *UserService) GetUserPreferences(ctx context.Context, firebaseUID string) (*model.NotificationPreference, error) {
	pref, err := s.userRepo.FindPreferencesByFirebaseUID(ctx, firebaseUID)
	if err != nil {
		return nil, err
	}

	if !canUseEmailNotifications(pref.Email, pref.EmailVerified) {
		pref.Notifications.EmailEnabled = false
	}

	return pref, nil
}

// UpdateLocation persists the user's most recent GPS coordinates.
func (s *UserService) UpdateLocation(ctx context.Context, userID string, latitude, longitude float64) error {
	log := util.GetLogger()
	if err := s.userRepo.UpsertLocation(ctx, userID, latitude, longitude); err != nil {
		log.Error().Err(err).Str("user_id", userID).Msg("Failed to update user location")
		return err
	}
	return nil
}

// UpdateNotificationChannelPreferences updates push and email channel toggles
// for the given user, validating that email can only be enabled with a verified
// email address.
func (s *UserService) UpdateNotificationChannelPreferences(ctx context.Context, userID string, pushEnabled bool, emailEnabled bool) error {
	if err := s.validateEmailNotificationPreference(ctx, userID, emailEnabled); err != nil {
		return err
	}

	return s.userRepo.UpsertNotificationChannelPreferences(ctx, userID, pushEnabled, emailEnabled)
}

// UpdateLocationByFirebaseUID resolves the internal user from a Firebase UID
// and updates their GPS coordinates.
func (s *UserService) UpdateLocationByFirebaseUID(ctx context.Context, firebaseUID string, latitude, longitude float64) error {
	log := util.GetLogger()

	// Find user by Firebase UID first
	user, err := s.userRepo.FindByFirebaseUID(ctx, firebaseUID)
	if err != nil {
		log.Error().Err(err).Str("firebase_uid", firebaseUID).Msg("User not found for location update")
		return err
	}

	if err := s.userRepo.UpsertLocation(ctx, user.ID, latitude, longitude); err != nil {
		log.Error().Err(err).Str("user_id", user.ID).Msg("Failed to update user location")
		return err
	}
	return nil
}

// UpdateNotifyRadiusPreferences updates the user's preferred notification radius
// (in kilometres) used to determine which alerts they receive.
func (s *UserService) UpdateNotifyRadiusPreferences(ctx context.Context, userID string, radius float64) error {
	log := util.GetLogger()

	if err := s.userRepo.UpsertNotifyRadiusPreferences(ctx, userID, radius); err != nil {
		log.Error().Err(err).Str("user_id", userID).Msg("Failed to update user notify radius")
		return err
	}
	return nil
}

// UpdatePreferences is a convenience method that updates the user's notification
// radius, minimum severity threshold, and enabled channel list in one call.
// Channel names are mapped from the "email" / "push" / "fcm" string tokens.
func (s *UserService) UpdatePreferences(ctx context.Context, userID string, radius float64, severity string, channels []string) error {
	log := util.GetLogger()

	email := false
	push := false

	for _, ch := range channels {
		switch ch {
		case "email":
			email = true
		case "push", "fcm":
			push = true
		}
	}

	if err := s.validateEmailNotificationPreference(ctx, userID, email); err != nil {
		return err
	}

	if err := s.userRepo.UpsertNotificationPreferences(ctx, userID, radius, severity, email, push); err != nil {
		log.Error().Err(err).Str("user_id", userID).Msg("Failed to update user preferences")
		return err
	}
	return nil
}

// validateEmailNotificationPreference returns an error if the user is trying to
// enable email notifications without a verified email address.
func (s *UserService) validateEmailNotificationPreference(ctx context.Context, userID string, emailEnabled bool) error {
	if !emailEnabled {
		return nil
	}

	user, err := s.userRepo.FindByID(ctx, userID)
	if err != nil {
		return err
	}

	if !canUseEmailNotifications(user.Email, user.Verified) {
		return ErrEmailNotificationsRequireVerifiedEmail
	}

	return nil
}

// canUseEmailNotifications reports whether the given email is non-empty and verified.
func canUseEmailNotifications(email string, verified bool) bool {
	return strings.TrimSpace(email) != "" && verified
}
