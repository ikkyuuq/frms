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

// FCMChannel is a NotificationChannel implementation that delivers alerts as
// push notifications via Firebase Cloud Messaging. It automatically marks
// invalid or unregistered tokens so they are excluded from future deliveries.
type FCMChannel struct {
	messaging    *client.MessagingClient
	endpointRepo *repository.NotificationEndpointRepository
}

// NewFCMChannel creates an FCMChannel wired with the given messaging client
// and endpoint repository (used for token lifecycle management).
func NewFCMChannel(
	messaging *client.MessagingClient,
	endpointRepo *repository.NotificationEndpointRepository,
) *FCMChannel {
	return &FCMChannel{messaging: messaging, endpointRepo: endpointRepo}
}

// Type returns the FCM channel identifier.
func (c *FCMChannel) Type() model.NotificationChannel {
	return model.NotificationChannelFCM
}

// IsAvailableFor reports whether the user has at least one device token.
func (c *FCMChannel) IsAvailableFor(user *model.User) bool {
	return len(user.DeviceTokens) > 0
}

// Send delivers a push notification to every unique device token belonging to
// the user. Invalid tokens are automatically marked for exclusion.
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

	return nil
}

// SendBatch sends individual push notifications to each user sequentially.
func (c *FCMChannel) SendBatch(ctx context.Context, users []*model.User, alert *model.Alert) map[string]error {
	results := make(map[string]error, len(users))

	for _, user := range users {
		results[user.ID] = c.Send(ctx, user, alert)
	}

	return results
}

// buildAlertExtraData extracts emergency-specific metadata (team assignment,
// location coordinates) from the alert into a string map suitable for the FCM
// data payload. This enables the mobile app to render action buttons and
// focus the map on the emergency location.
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

// formatAlertMessage builds a standardised push notification title and body.
func formatAlertMessage(alert *model.Alert) (title, body string) {
	event := string(alert.Event)
	if len(event) > 0 {
		event = strings.ToUpper(event[:1]) + event[1:]
	}
	title = fmt.Sprintf("%s Alert", event)
	body = fmt.Sprintf("[%s] %s", strings.ToUpper(string(alert.Severity)), alert.Message)
	return
}

// IsInvalidFCMToken reports whether an FCM error indicates the target token is
// unregistered, invalid, or subject to a sender-id mismatch. Such tokens should
// be marked inactive to avoid repeated delivery failures.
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

// uniqueTokens deduplicates a token slice, preserving order and filtering blanks.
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
		unique = append(unique, token)
	}

	return unique
}
