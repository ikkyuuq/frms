package service

import (
	"context"
	"fmt"
	"strings"

	firebaseMessaging "firebase.google.com/go/v4/messaging"
	"github.com/fms/fms-server/internal/client"
	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/repository"
	"github.com/fms/fms-server/internal/util"
)

// FCMChannel sends push notifications via Firebase Cloud Messaging.
type FCMChannel struct {
	messaging    *client.MessagingClient
	endpointRepo *repository.NotificationEndpointRepository
}

// NewFCMChannel creates a new FCM notification channel.
func NewFCMChannel(
	messaging *client.MessagingClient,
	endpointRepo *repository.NotificationEndpointRepository,
) *FCMChannel {
	return &FCMChannel{messaging: messaging, endpointRepo: endpointRepo}
}

func (c *FCMChannel) Type() model.NotificationChannel {
	return model.NotificationChannelFCM
}

func (c *FCMChannel) IsAvailableFor(user *model.User) bool {
	return len(user.DeviceTokens) > 0
}

func (c *FCMChannel) Send(ctx context.Context, user *model.User, alert *model.Alert) error {
	log := util.GetLogger()

	if !c.IsAvailableFor(user) {
		return fmt.Errorf("user %s has no active notification endpoint", user.ID)
	}

	title, body := formatAlertMessage(alert)
	extraData := buildAlertExtraData(alert)

	var lastErr error
	successCount := 0

	for _, token := range uniqueTokens(user.DeviceTokens) {
		if err := c.messaging.SendNotification(ctx, token, title, body, extraData); err != nil {
			lastErr = err
			if IsInvalidFCMToken(err) && c.endpointRepo != nil {
				// Mark invalid eagerly so future fan-out skips dead endpoints.
				if markErr := c.endpointRepo.MarkTokenInvalid(ctx, token, err.Error()); markErr != nil {
					log.Error().Err(markErr).Msg("Failed to mark FCM token invalid")
				}
			}
			continue
		}

		successCount++
		if c.endpointRepo != nil {
			if err := c.endpointRepo.MarkTokenDelivered(ctx, token); err != nil {
				log.Error().Err(err).Msg("Failed to mark FCM token delivered")
			}
		}
	}

	if successCount == 0 {
		if lastErr != nil {
			return lastErr
		}
		return fmt.Errorf("failed to send to all FCM endpoints")
	}
	// Partial success is treated as success so one stale token does not block
	// delivery to the user's other active installations.

	return nil
}

func (c *FCMChannel) SendBatch(ctx context.Context, users []*model.User, alert *model.Alert) map[string]error {
	results := make(map[string]error, len(users))

	for _, user := range users {
		results[user.ID] = c.Send(ctx, user, alert)
	}

	return results
}

// buildAlertExtraData extracts emergency-specific metadata from the alert
// and returns it as a map to be merged into the FCM data payload.
// This allows the mobile app to detect team assignment notifications and
// show action buttons (Accept/Reject) and in-app force dialogs.
func buildAlertExtraData(alert *model.Alert) map[string]string {
	extra := make(map[string]string)

	if alert.Metadata != nil {
		if emergencyID, ok := alert.Metadata["emergency_id"].(string); ok && emergencyID != "" {
			extra["emergency_id"] = emergencyID
		}
		if teamID, ok := alert.Metadata["team_id"].(string); ok && teamID != "" {
			extra["team_id"] = teamID
			extra["type"] = "team_assignment"
		}
		if teamName, ok := alert.Metadata["team_name"].(string); ok && teamName != "" {
			extra["team_name"] = teamName
		}
	}

	// Include location so the mobile app can focus the map on the emergency
	if alert.Location != nil {
		extra["latitude"] = fmt.Sprintf("%f", alert.Location.Latitude)
		extra["longitude"] = fmt.Sprintf("%f", alert.Location.Longitude)
	}

	return extra
}

// formatAlertMessage creates a consistent title/body for alert notifications.
func formatAlertMessage(alert *model.Alert) (title, body string) {
	event := string(alert.Event)
	if len(event) > 0 {
		event = strings.ToUpper(event[:1]) + event[1:]
	}
	title = fmt.Sprintf("%s Alert", event)
	body = fmt.Sprintf("[%s] %s", strings.ToUpper(string(alert.Severity)), alert.Message)
	return
}

// IsInvalidFCMToken checks if an FCM error indicates the token is no longer valid.
func IsInvalidFCMToken(err error) bool {
	if err == nil {
		return false
	}

	if firebaseMessaging.IsUnregistered(err) {
		return true
	}

	msg := strings.ToLower(err.Error())
	return strings.Contains(msg, "registration-token-not-registered") ||
		strings.Contains(msg, "invalid-registration-token") ||
		strings.Contains(msg, "senderid mismatch") ||
		strings.Contains(msg, "sender id mismatch") ||
		strings.Contains(msg, "messaging/registration-token-not-registered") ||
		strings.Contains(msg, "messaging/invalid-registration-token") ||
		strings.Contains(msg, "messaging/unregistered") ||
		strings.Contains(msg, "unregistered")
}

func uniqueTokens(tokens []string) []string {
	if len(tokens) == 0 {
		return nil
	}

	seen := make(map[string]struct{}, len(tokens))
	unique := make([]string, 0, len(tokens))
	for _, token := range tokens {
		if token == "" {
			continue
		}
		if _, ok := seen[token]; ok {
			continue
		}
		seen[token] = struct{}{}
		// Preserve first-seen order to keep send attempts deterministic for logs.
		unique = append(unique, token)
	}

	return unique
}
