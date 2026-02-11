package service

import (
	"context"

	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/repository"
	"github.com/fms/fms-server/internal/util"
)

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

func (s *UserService) GetUserPreferences(ctx context.Context, firebaseUID string) (*model.NotificationPreference, error) {
	return s.userRepo.FindPreferencesByFirebaseUID(ctx, firebaseUID)
}

func (s *UserService) UpdateLocation(ctx context.Context, userID string, latitude, longitude float64) error {
	log := util.GetLogger()
	if err := s.userRepo.UpsertLocation(ctx, userID, latitude, longitude); err != nil {
		log.Error().Err(err).Str("user_id", userID).Msg("Failed to update user location")
		return err
	}
	return nil
}

func (s *UserService) UpdateNotificationChannelPreferences(ctx context.Context, userID string, pushEnabled bool, emailEnabled bool, smsEnabled bool) error {
	return s.userRepo.UpsertNotificationChannelPreferences(ctx, userID, pushEnabled, emailEnabled, smsEnabled)
}

// UpdateLocationByFirebaseUID updates user location using Firebase UID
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
	sms := false
	push := false

	for _, ch := range channels {
		switch ch {
		case "email":
			email = true
		case "sms":
			sms = true
		case "push", "fcm":
			push = true
		}
	}

	if err := s.userRepo.UpsertNotificationPreferences(ctx, userID, radius, severity, email, sms, push); err != nil {
		log.Error().Err(err).Str("user_id", userID).Msg("Failed to update user preferences")
		return err
	}
	return nil
}

// ClearDeviceToken clears invalid FCM token from user
func (s *UserService) ClearDeviceToken(ctx context.Context, userID string) error {
	log := util.GetLogger()

	if err := s.userRepo.ClearDeviceToken(ctx, userID); err != nil {
		log.Error().Err(err).Str("user_id", userID).Msg("Failed to clear device token")
		return err
	}

	log.Info().Str("user_id", userID).Msg("Cleared invalid device token")
	return nil
}
