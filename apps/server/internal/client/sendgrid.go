package client

import (
	"context"
	"html"

	"github.com/fms/fms-server/internal/config"
	"github.com/fms/fms-server/internal/util"
	"github.com/sendgrid/sendgrid-go"
	"github.com/sendgrid/sendgrid-go/helpers/mail"
)

type SendGridClient struct {
	client *sendgrid.Client
	from   *mail.Email
}

func NewSendGridClient(cfg *config.SendGridConfig) *SendGridClient {
	return &SendGridClient{
		client: sendgrid.NewSendClient(cfg.APIKey),
		// From identity is centralized in config so per-email callers cannot spoof
		// sender metadata.
		from: mail.NewEmail(cfg.FromName, cfg.FromAddress),
	}
}

func (s *SendGridClient) SendEmail(ctx context.Context, to *mail.Email, subject, content string) error {
	log := util.GetLogger()

	// Escape user-provided text to prevent HTML injection in email clients while
	// still sending a plain-text alternative for clients that ignore HTML.
	htmlContent := "<strong>" + html.EscapeString(content) + "</strong>"
	message := mail.NewSingleEmail(s.from, subject, to, content, htmlContent)

	_, err := s.client.SendWithContext(ctx, message)
	if err != nil {
		log.Error().Err(err).Str("to", to.Address).Str("subject", subject).Msg("Failed to send email")
		return err
	}
	return nil
}
