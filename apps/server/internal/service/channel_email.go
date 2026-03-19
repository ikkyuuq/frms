package service

import (
	"context"
	"fmt"
	"strings"

	"github.com/fms/fms-server/internal/client"
	"github.com/fms/fms-server/internal/model"
	"github.com/sendgrid/sendgrid-go/helpers/mail"
)

// EmailChannel is a NotificationChannel implementation that delivers alerts
// via SendGrid transactional email. It is available only to users with a
// non-empty email address.
type EmailChannel struct {
	sendgrid *client.SendGridClient
}

// NewEmailChannel creates an EmailChannel backed by the given SendGrid client.
func NewEmailChannel(sendgrid *client.SendGridClient) *EmailChannel {
	return &EmailChannel{sendgrid: sendgrid}
}

// Type returns the email channel identifier.
func (c *EmailChannel) Type() model.NotificationChannel {
	return model.NotificationChannelEmail
}

// IsAvailableFor reports whether the user has an email address on file.
func (c *EmailChannel) IsAvailableFor(user *model.User) bool {
	return user.Email != ""
}

// Send delivers a single alert email to the user via SendGrid.
func (c *EmailChannel) Send(ctx context.Context, user *model.User, alert *model.Alert) error {
	if !c.IsAvailableFor(user) {
		return fmt.Errorf("user %s has no email address", user.ID)
	}

	subject, content := formatEmailContent(alert)
	to := mail.NewEmail(user.DisplayName, user.Email)
	return c.sendgrid.SendEmail(ctx, to, subject, content)
}

// SendBatch sends individual emails to each user (SendGrid free tier does not
// support true batch sending).
func (c *EmailChannel) SendBatch(ctx context.Context, users []*model.User, alert *model.Alert) map[string]error {
	results := make(map[string]error, len(users))

	// SendGrid free tier doesn't support true batch, send individually
	for _, user := range users {
		results[user.ID] = c.Send(ctx, user, alert)
	}

	return results
}

// formatEmailContent builds the subject line and plain-text body for an alert email.
func formatEmailContent(alert *model.Alert) (subject, content string) {
	subject = fmt.Sprintf("[%s Alert] %s", strings.ToUpper(string(alert.Severity)), alert.Event)

	content = fmt.Sprintf("Alert: %s\nSeverity: %s\nMessage: %s",
		alert.Event, alert.Severity, alert.Message)

	if alert.Location != nil {
		content += fmt.Sprintf("\nLocation: %.6f, %.6f", alert.Location.Latitude, alert.Location.Longitude)
	}

	return
}
