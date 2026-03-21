package service

import (
	"context"
	"time"

	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/repository"
	"github.com/fms/fms-server/internal/util"
)

// NotificationService orchestrates alert delivery across all registered channels.
// It handles user targeting, severity filtering, deduplication, and tracking.
//
// To add a new notification channel:
//  1. Implement the NotificationChannel interface (see channel.go)
//  2. Register it in the ChannelRegistry during app startup (main.go)
type NotificationService struct {
	userService      *UserService
	notificationRepo *repository.NotificationRepository
	endpointRepo     *repository.NotificationEndpointRepository
	channels         *ChannelRegistry
}

func NewNotificationService(
	userService *UserService,
	notificationRepo *repository.NotificationRepository,
	endpointRepo *repository.NotificationEndpointRepository,
	channels *ChannelRegistry,
) *NotificationService {
	return &NotificationService{
		userService:      userService,
		notificationRepo: notificationRepo,
		endpointRepo:     endpointRepo,
		channels:         channels,
	}
}

// SendAlertToNearbyUsers sends an alert to users within the target radius.
// Users in alert.ExcludeUserIDs are skipped.
// Emergency alerts are broadcast to all nearby users regardless of channel/severity preferences.
func (s *NotificationService) SendAlertToNearbyUsers(ctx context.Context, alert *model.Alert, radius float64) error {
	log := util.GetLogger()

	users, err := s.userService.GetUserInRadius(ctx, alert.Location, radius)
	if err != nil {
		log.Error().Err(err).Str("alert_id", alert.ID).Msg("Failed to get users in radius")
		return err
	}

	isEmergencyBroadcast := alert.Event == model.AlertEventEmergency

	log.Info().
		Int("user_count", len(users)).
		Str("alert_id", alert.ID).
		Str("severity", string(alert.Severity)).
		Float64("radius", radius).
		Bool("emergency_broadcast", isEmergencyBroadcast).
		Msg("Found users in radius for alert")

	excludeSet := toSet(alert.ExcludeUserIDs)
	notifiedCount := 0
	skippedCount := 0

	for _, user := range users {
		if err := ctx.Err(); err != nil {
			log.Error().Err(err).Str("alert_id", alert.ID).Msg("Nearby notification aborted")
			return err
		}

		// Exclude the requester (or any other excluded user)
		if excludeSet[user.ID] {
			log.Debug().
				Str("user_id", user.ID).
				Str("alert_id", alert.ID).
				Msg("Skipping user - in exclusion list (requester)")
			skippedCount++
			continue
		}

		if !isEmergencyBroadcast {
			// Severity filter (non-emergency only)
			if !shouldNotifyBySeverity(alert.Severity, user.MinAlertSeverity) {
				log.Debug().
					Str("user_id", user.ID).
					Str("alert_severity", string(alert.Severity)).
					Str("user_threshold", user.MinAlertSeverity).
					Msg("Skipping user - severity below threshold")
				skippedCount++
				continue
			}
		}

		// Deduplication: skip if already notified for this alert
		exists, err := s.notificationRepo.HasNotification(ctx, alert.ID, user.ID)
		if err != nil {
			if ctx.Err() != nil {
				return ctx.Err()
			}
			log.Error().Err(err).Str("user_id", user.ID).Str("alert_id", alert.ID).Msg("Failed to check existing notification")
			continue
		}
		if exists {
			log.Debug().Str("user_id", user.ID).Str("alert_id", alert.ID).Msg("Skipping user - already notified")
			skippedCount++
			continue
		}

		// Emergency broadcasts intentionally bypass user channel preferences so
		// critical incidents are not muted by opt-out settings.
		var sent bool
		if isEmergencyBroadcast {
			// Force emergency broadcast so nearby users are always notified.
			sent = s.sendToUserAllChannels(ctx, user, alert)
		} else {
			sent = s.sendToUser(ctx, user, alert)
		}
		if sent {
			notifiedCount++
		}
	}

	log.Info().
		Int("notified", notifiedCount).
		Int("skipped", skippedCount).
		Int("total_users", len(users)).
		Str("alert_id", alert.ID).
		Msg("Alert notification processing complete")
	return nil
}

// NotifyAuthorities sends alert to all authority and admin users via all available channels.
func (s *NotificationService) NotifyAuthorities(ctx context.Context, alert *model.Alert) error {
	log := util.GetLogger()

	memberAuthorities, err1 := s.userService.FindByRole(ctx, string(model.UserRoleResponder))
	if err1 != nil {
		log.Error().Err(err1).Msg("Failed to find member authorities")
	}

	adminAuthorities, err2 := s.userService.FindByRole(ctx, string(model.UserRoleResponderAdmin))
	if err2 != nil {
		log.Error().Err(err2).Msg("Failed to find admin authorities")
	}

	superAdmins, err3 := s.userService.FindByRole(ctx, string(model.UserRoleAdmin))
	if err3 != nil {
		log.Error().Err(err3).Msg("Failed to find admins")
	}

	recipients := append(memberAuthorities, adminAuthorities...)
	recipients = append(recipients, superAdmins...)

	excludeSet := toSet(alert.ExcludeUserIDs)

	log.Info().
		Int("member_authorities", len(memberAuthorities)).
		Int("admin_authorities", len(adminAuthorities)).
		Int("admins", len(superAdmins)).
		Int("total", len(recipients)).
		Int("excluded", len(excludeSet)).
		Str("alert_id", alert.ID).
		Msg("Notifying authorities and admins")

	notifiedCount := 0

	for _, user := range recipients {
		if err := ctx.Err(); err != nil {
			log.Error().Err(err).Str("alert_id", alert.ID).Msg("Authority notification aborted")
			return err
		}

		if excludeSet[user.ID] {
			log.Debug().Str("user_id", user.ID).Msg("Skipping authority - in exclusion list (requester)")
			continue
		}

		exists, err := s.notificationRepo.HasNotification(ctx, alert.ID, user.ID)
		if err != nil {
			if ctx.Err() != nil {
				return ctx.Err()
			}
			log.Error().Err(err).Str("user_id", user.ID).Str("alert_id", alert.ID).Msg("Failed to check existing authority notification")
			continue
		}
		if exists {
			log.Debug().Str("user_id", user.ID).Msg("Authority already notified")
			continue
		}

		// Authorities are sent through every viable channel to maximize delivery
		// during escalation workflows.
		sent := s.sendToUserAllChannels(ctx, user, alert)
		if sent {
			notifiedCount++
		}
	}

	log.Info().Int("notified", notifiedCount).Int("total", len(recipients)).Str("alert_id", alert.ID).Msg("Authority notification complete")
	return nil
}

// NotifyTeamLeads sends alert to team leads of a specific team.
func (s *NotificationService) NotifyTeamLeads(ctx context.Context, alert *model.Alert, teamLeads []*model.User) error {
	log := util.GetLogger()

	log.Info().
		Int("team_leads", len(teamLeads)).
		Str("alert_id", alert.ID).
		Msg("Notifying team leads")

	notifiedCount := 0
	excludeSet := toSet(alert.ExcludeUserIDs)

	for _, user := range teamLeads {
		if err := ctx.Err(); err != nil {
			log.Error().Err(err).Str("alert_id", alert.ID).Msg("Team lead notification aborted")
			return err
		}

		if excludeSet[user.ID] {
			log.Debug().Str("user_id", user.ID).Msg("Skipping team lead - in exclusion list")
			continue
		}

		exists, err := s.notificationRepo.HasNotification(ctx, alert.ID, user.ID)
		if err != nil {
			if ctx.Err() != nil {
				return ctx.Err()
			}
			log.Error().Err(err).Str("user_id", user.ID).Str("alert_id", alert.ID).Msg("Failed to check existing team-lead notification")
			continue
		}
		if exists {
			log.Debug().Str("user_id", user.ID).Msg("Team lead already notified")
			continue
		}

		sent := s.sendToUserAllChannels(ctx, user, alert)
		if sent {
			notifiedCount++
		}
	}

	log.Info().Int("notified", notifiedCount).Int("total", len(teamLeads)).Str("alert_id", alert.ID).Msg("Team lead notification complete")
	return nil
}

// sendToUser sends a notification via the user's enabled channels.
func (s *NotificationService) sendToUser(ctx context.Context, user *model.User, alert *model.Alert) bool {
	log := util.GetLogger()
	sent := false

	for _, ch := range s.channels.All() {
		if ctx.Err() != nil {
			return sent
		}

		if !s.isChannelEnabledForUser(ch.Type(), user) {
			continue
		}

		targetUser := user
		if ch.Type() == model.NotificationChannelFCM {
			if s.endpointRepo == nil {
				continue
			}
			tokens, err := s.endpointRepo.FindActiveTokensByUserID(ctx, user.ID)
			if err != nil {
				if ctx.Err() != nil {
					return sent
				}
				log.Error().Err(err).Str("user_id", user.ID).Msg("Failed to load active notification endpoints")
				continue
			}
			if len(tokens) == 0 {
				continue
			}
			// Clone to avoid mutating shared user state that may be reused by callers.
			copyUser := *user
			copyUser.DeviceTokens = tokens
			targetUser = &copyUser
		}

		if !ch.IsAvailableFor(targetUser) {
			log.Warn().
				Str("user_id", user.ID).
				Str("channel", string(ch.Type())).
				Msg("Channel enabled but not available for user")
			continue
		}

		if s.deliverViaChannel(ctx, ch, targetUser, alert) {
			sent = true
		}
	}

	return sent
}

// sendToUserAllChannels sends via all available channels (for authorities).
func (s *NotificationService) sendToUserAllChannels(ctx context.Context, user *model.User, alert *model.Alert) bool {
	log := util.GetLogger()
	sent := false

	for _, ch := range s.channels.All() {
		if ctx.Err() != nil {
			return sent
		}

		targetUser := user
		if ch.Type() == model.NotificationChannelFCM {
			if s.endpointRepo == nil {
				continue
			}
			tokens, err := s.endpointRepo.FindActiveTokensByUserID(ctx, user.ID)
			if err != nil {
				if ctx.Err() != nil {
					return sent
				}
				log.Error().Err(err).Str("user_id", user.ID).Msg("Failed to load active notification endpoints")
				continue
			}
			if len(tokens) == 0 {
				continue
			}
			// Clone to avoid leaking transient token lists into cached user objects.
			copyUser := *user
			copyUser.DeviceTokens = tokens
			targetUser = &copyUser
		}

		if !ch.IsAvailableFor(targetUser) {
			continue
		}
		if s.deliverViaChannel(ctx, ch, targetUser, alert) {
			sent = true
		}
	}

	return sent
}

// deliverViaChannel creates a notification record, sends via the channel,
// and updates the status. Returns true if delivery succeeded.
func (s *NotificationService) deliverViaChannel(
	ctx context.Context,
	ch NotificationChannel,
	user *model.User,
	alert *model.Alert,
) bool {
	log := util.GetLogger()
	if err := ctx.Err(); err != nil {
		return false
	}

	// Persist first so we keep an auditable delivery attempt even when channel
	// transport fails after this point.
	notification := &model.Notification{
		UserID:    user.ID,
		AlertID:   alert.ID,
		Channel:   ch.Type(),
		Status:    model.NotificationStatusPending,
		CreatedAt: time.Now(),
	}

	if err := s.notificationRepo.CreateNotification(ctx, notification); err != nil {
		log.Error().Err(err).
			Str("user_id", user.ID).
			Str("channel", string(ch.Type())).
			Msg("Failed to create notification record")
		return false
	}

	// Attempt delivery after persistence to preserve idempotency checks.
	if err := ch.Send(ctx, user, alert); err != nil {
		log.Error().Err(err).
			Str("user_id", user.ID).
			Str("channel", string(ch.Type())).
			Msg("Failed to send notification")
		s.notificationRepo.UpdateNotificationStatus(ctx, notification.ID, model.NotificationStatusFailed)

		return false
	}

	s.notificationRepo.UpdateNotificationStatus(ctx, notification.ID, model.NotificationStatusSent)
	log.Info().
		Str("user_id", user.ID).
		Str("channel", string(ch.Type())).
		Str("alert_id", alert.ID).
		Msg("Notification sent successfully")
	return true
}

// isChannelEnabledForUser checks if a specific channel is enabled in the user's preferences.
func (s *NotificationService) isChannelEnabledForUser(channelType model.NotificationChannel, user *model.User) bool {
	switch channelType {
	case model.NotificationChannelFCM:
		return user.PushEnabled
	case model.NotificationChannelEmail:
		return user.EmailEnabled && canUseEmailNotifications(user.Email, user.Verified)
	default:
		// TODO: Future channels: default to enabled so new channels work immediately
		return true
	}
}

// shouldNotifyBySeverity checks if alert severity meets user's threshold.
func shouldNotifyBySeverity(alertSeverity model.AlertSeverity, userThreshold string) bool {
	// "warning" is treated as equivalent to "danger" for backward compatibility
	// with clients that still send warning as their threshold value.
	levels := map[string]int{"info": 1, "warning": 2, "danger": 2, "critical": 3}

	alertLevel := levels[string(alertSeverity)]
	thresholdLevel := levels[userThreshold]

	// If threshold not found or empty, default to "info" (notify for everything)
	if thresholdLevel == 0 {
		thresholdLevel = 1
	}

	return alertLevel >= thresholdLevel
}

// --- Query methods ---

func (s *NotificationService) CreateNotification(ctx context.Context, notification *model.Notification) error {
	return s.notificationRepo.CreateNotification(ctx, notification)
}

func (s *NotificationService) UpdateNotificationStatus(ctx context.Context, notificationID string, status model.NotificationStatus) error {
	return s.notificationRepo.UpdateNotificationStatus(ctx, notificationID, status)
}

func (s *NotificationService) FindUserNotifications(ctx context.Context, userID string) ([]model.Notification, error) {
	return s.notificationRepo.FindNotificationByUserID(ctx, userID)
}

func (s *NotificationService) FindUserNotificationsWithAlerts(ctx context.Context, userID string) ([]model.NotificationWithAlert, error) {
	return s.notificationRepo.FindNotificationsWithAlertByUserID(ctx, userID)
}

func (s *NotificationService) MarkAsRead(ctx context.Context, notificationID string) error {
	return s.notificationRepo.MarkAsRead(ctx, notificationID)
}

func (s *NotificationService) MarkAllAsReadByFirebaseUID(ctx context.Context, firebaseUID string) error {
	return s.notificationRepo.MarkAllAsReadByFirebaseUID(ctx, firebaseUID)
}

func (s *NotificationService) CountUnreadByFirebaseUID(ctx context.Context, firebaseUID string) (int, error) {
	return s.notificationRepo.CountUnreadByFirebaseUID(ctx, firebaseUID)
}

func (s *NotificationService) FindUserNotificationsWithAlertsByFirebaseUID(ctx context.Context, firebaseUID string) ([]model.NotificationWithAlert, error) {
	return s.notificationRepo.FindNotificationsWithAlertByFirebaseUID(ctx, firebaseUID)
}

func (s *NotificationService) FindNotificationByID(ctx context.Context, notificationID string) (*model.Notification, error) {
	return s.notificationRepo.FindNotificationByID(ctx, notificationID)
}

func (s *NotificationService) MarkAllAsReadByUserID(ctx context.Context, userID string) error {
	return s.notificationRepo.MarkAllAsReadByUserID(ctx, userID)
}

func (s *NotificationService) CountUnreadByUserID(ctx context.Context, userID string) (int, error) {
	return s.notificationRepo.CountUnreadByUserID(ctx, userID)
}

// toSet converts a string slice to a set (map)
func toSet(ids []string) map[string]bool {
	// Duplicate IDs naturally collapse to one key, which keeps exclusion checks
	// deterministic even when upstream inputs contain repeats.
	m := make(map[string]bool, len(ids))
	for _, id := range ids {
		m[id] = true
	}
	return m
}
