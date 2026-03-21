package service

import (
	"context"
	"errors"
	"strings"

	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/repository"
	"github.com/fms/fms-server/internal/util"
)

var ErrEmailNotificationsRequireVerifiedEmail = errors.New("email notifications require a verified email address")

type UserService struct {
	userRepo *repository.UserRepository
}

func NewUserService(userRepo *repository.UserRepository) *UserService {
	return &UserService{
		userRepo: userRepo,
	}
}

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

func (s *UserService) GetUserPreferences(ctx context.Context, firebaseUID string) (*model.NotificationPreference, error) {
	pref, err := s.userRepo.FindPreferencesByFirebaseUID(ctx, firebaseUID)
	if err != nil {
		return nil, err
	}

	if !canUseEmailNotifications(pref.Email, pref.EmailVerified) {
		// Force-disable email channel in response payload so clients cannot re-enable
		// it locally when account data is stale.
		pref.Notifications.EmailEnabled = false
	}

	return pref, nil
}

func (s *UserService) UpdateLocation(ctx context.Context, userID string, latitude, longitude float64) error {
	log := util.GetLogger()
	if err := s.userRepo.UpsertLocation(ctx, userID, latitude, longitude); err != nil {
		log.Error().Err(err).Str("user_id", userID).Msg("Failed to update user location")
		return err
	}
	return nil
}

func (s *UserService) UpdateNotificationChannelPreferences(ctx context.Context, userID string, pushEnabled bool, emailEnabled bool) error {
	if err := s.validateEmailNotificationPreference(ctx, userID, emailEnabled); err != nil {
		return err
	}

	return s.userRepo.UpsertNotificationChannelPreferences(ctx, userID, pushEnabled, emailEnabled)
}

// UpdateLocationByFirebaseUID updates user location using Firebase UID
func (s *UserService) UpdateLocationByFirebaseUID(ctx context.Context, firebaseUID string, latitude, longitude float64) error {
	log := util.GetLogger()

	// Find user by Firebase UID first
	// This keeps write paths on internal UUIDs while allowing auth middleware to
	// pass Firebase identity directly.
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

func (s *UserService) UpdateNotifyRadiusPreferences(ctx context.Context, userID string, radius float64) error {
	log := util.GetLogger()

	if err := s.userRepo.UpsertNotifyRadiusPreferences(ctx, userID, radius); err != nil {
		log.Error().Err(err).Str("user_id", userID).Msg("Failed to update user notify radius")
		return err
	}
	return nil
}

func (s *UserService) UpdatePreferences(ctx context.Context, userID string, radius float64, severity string, channels []string) error {
	log := util.GetLogger()

	email := false
	push := false

	// Start from all-disabled and enable only explicit channel selections.
	for _, ch := range channels {
		switch ch {
		case "email":
			email = true
		case "push", "fcm":
			// Accept both labels to stay compatible with older clients.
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

func (s *UserService) validateEmailNotificationPreference(ctx context.Context, userID string, emailEnabled bool) error {
	// Skip DB lookup unless caller is trying to enable the email channel.
	if !emailEnabled {
		return nil
	}

	user, err := s.userRepo.FindByID(ctx, userID)
	if err != nil {
		return err
	}

	if !canUseEmailNotifications(user.Email, user.Verified) {
		// Explicit domain error lets handlers return actionable validation feedback.
		return ErrEmailNotificationsRequireVerifiedEmail
	}

	return nil
}

func canUseEmailNotifications(email string, verified bool) bool {
	return strings.TrimSpace(email) != "" && verified
}
