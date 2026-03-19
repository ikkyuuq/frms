// Package client provides wrappers around external service SDKs.
//
// This file contains the SendGrid email client used for delivering alert
// notification emails to end users.
package client

import (
	"context"
	"html"

	"github.com/fms/fms-server/internal/config"
	"github.com/fms/fms-server/internal/util"
	"github.com/sendgrid/sendgrid-go"
	"github.com/sendgrid/sendgrid-go/helpers/mail"
)

// SendGridClient holds the SendGrid API client and the configured sender identity.
type SendGridClient struct {
	client *sendgrid.Client
	from   *mail.Email
}

// NewSendGridClient creates a new SendGrid client from the email configuration.
func NewSendGridClient(cfg *config.SendGridConfig) *SendGridClient {
	return &SendGridClient{
		client: sendgrid.NewSendClient(cfg.APIKey),
		from:   mail.NewEmail(cfg.FromName, cfg.FromAddress),
	}
}

// SendEmail sends a transactional email via SendGrid. The plain text content is
// also provided as a minimal HTML body. Returns an error if delivery fails.
func (s *SendGridClient) SendEmail(ctx context.Context, to *mail.Email, subject, content string) error {
	log := util.GetLogger()

	htmlContent := "<strong>" + html.EscapeString(content) + "</strong>"
	message := mail.NewSingleEmail(s.from, subject, to, content, htmlContent)

	_, err := s.client.SendWithContext(ctx, message)
	if err != nil {
		log.Error().Err(err).Str("to", to.Address).Str("subject", subject).Msg("Failed to send email")
		return err
	}
	return nil
}
