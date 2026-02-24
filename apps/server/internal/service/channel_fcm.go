package service

import (
	"context"
	"fmt"
	"strings"

	"github.com/fms/fms-server/internal/client"
	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/util"
)

// FCMChannel sends push notifications via Firebase Cloud Messaging.
type FCMChannel struct {
	messaging *client.MessagingClient
}

// NewFCMChannel creates a new FCM notification channel.
func NewFCMChannel(messaging *client.MessagingClient) *FCMChannel {
	return &FCMChannel{messaging: messaging}
}

func (c *FCMChannel) Type() model.NotificationChannel {
	return model.NotificationChannelFCM
}

func (c *FCMChannel) IsAvailableFor(user *model.User) bool {
	return user.DeviceToken != nil && *user.DeviceToken != ""
}

func (c *FCMChannel) Send(ctx context.Context, user *model.User, alert *model.Alert) error {
	if !c.IsAvailableFor(user) {
		return fmt.Errorf("user %s has no device token", user.ID)
	}

	title, body := formatAlertMessage(alert)
	extraData := buildAlertExtraData(alert)
	return c.messaging.SendNotification(ctx, *user.DeviceToken, title, body, extraData)
}

func (c *FCMChannel) SendBatch(ctx context.Context, users []*model.User, alert *model.Alert) map[string]error {
	log := util.GetLogger()
	results := make(map[string]error, len(users))

	// Collect tokens for multicast
	tokens := make([]string, 0, len(users))
	tokenToUser := make(map[int]*model.User, len(users))

	for _, user := range users {
		if !c.IsAvailableFor(user) {
			results[user.ID] = fmt.Errorf("no device token")
			continue
		}
		tokenToUser[len(tokens)] = user
		tokens = append(tokens, *user.DeviceToken)
	}

	if len(tokens) == 0 {
		return results
	}

	title, body := formatAlertMessage(alert)
	extraData := buildAlertExtraData(alert)

	// Use multicast for efficiency (up to 500 tokens per call, FCM limit)
	const batchSize = 500
	for i := 0; i < len(tokens); i += batchSize {
		end := i + batchSize
		if end > len(tokens) {
			end = len(tokens)
		}
		batch := tokens[i:end]

		if err := c.messaging.SendMulticastNotification(ctx, batch, title, body, extraData); err != nil {
			log.Warn().Err(err).Int("batch_size", len(batch)).Msg("FCM multicast batch had failures")
			// Mark all in this batch as potentially failed
			for j := i; j < end; j++ {
				if user, ok := tokenToUser[j]; ok {
					results[user.ID] = err
				}
			}
		} else {
			for j := i; j < end; j++ {
				if user, ok := tokenToUser[j]; ok {
					results[user.ID] = nil
				}
			}
		}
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
	msg := err.Error()
	return strings.Contains(msg, "registration-token-not-registered") ||
		strings.Contains(msg, "invalid-registration-token") ||
		strings.Contains(msg, "not found") ||
		strings.Contains(msg, "Auth error from APNS or Web Push Service") ||
		strings.Contains(msg, "auth error") ||
		strings.Contains(msg, "unregistered") ||
		strings.Contains(msg, "invalid token")
}
