package repository

import (
	"context"
	"fmt"

	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/util"
	"github.com/jackc/pgx/v5/pgxpool"
)

type NotificationEndpointRepository struct {
	db *pgxpool.Pool
}

func NewNotificationEndpointRepository(db *pgxpool.Pool) *NotificationEndpointRepository {
	return &NotificationEndpointRepository{db: db}
}

func (r *NotificationEndpointRepository) UpsertActiveEndpoint(
	ctx context.Context,
	userID,
	token,
	installationID string,
	platform model.NotificationPlatform,
	appVersion *string,
) error {
	log := util.GetLogger()

	query := `
		INSERT INTO user_notification_endpoints
			(user_id, token, platform, installation_id, app_version, status, failure_count, last_seen_at, last_validated_at)
		VALUES
			($1, $2, $3, $4, $5, 'active', 0, NOW(), NOW())
		ON CONFLICT (platform, installation_id)
		DO UPDATE SET
			user_id = EXCLUDED.user_id,
			token = EXCLUDED.token,
			app_version = EXCLUDED.app_version,
			status = 'active',
			failure_count = 0,
			last_error = NULL,
			last_seen_at = NOW(),
			last_validated_at = NOW(),
			updated_at = NOW()
	`
	// Conflict key uses installation identity instead of token because FCM/APNS
	// tokens rotate; we still want one active endpoint record per app install.

	if _, err := r.db.Exec(ctx, query, userID, token, platform, installationID, appVersion); err != nil {
		log.Error().Err(err).
			Str("user_id", userID).
			Str("platform", string(platform)).
			Str("installation_id", installationID).
			Msg("Failed to upsert notification endpoint")
		return err
	}

	return nil
}

func (r *NotificationEndpointRepository) RevokeEndpointByInstallation(
	ctx context.Context,
	userID,
	installationID string,
	platform model.NotificationPlatform,
) error {
	log := util.GetLogger()

	query := `
		UPDATE user_notification_endpoints
		SET status = 'revoked', updated_at = NOW()
		WHERE user_id = $1
		  AND platform = $2
		  AND installation_id = $3
		  AND status <> 'revoked'
	`

	if _, err := r.db.Exec(ctx, query, userID, platform, installationID); err != nil {
		log.Error().Err(err).
			Str("user_id", userID).
			Str("platform", string(platform)).
			Str("installation_id", installationID).
			Msg("Failed to revoke notification endpoint")
		return err
	}
	// No-op when already revoked or missing endpoint keeps logout/revoke idempotent.

	return nil
}

func (r *NotificationEndpointRepository) FindActiveTokensByUserID(ctx context.Context, userID string) ([]string, error) {
	query := `
		SELECT DISTINCT token
		FROM user_notification_endpoints
		WHERE user_id = $1
		  AND status = 'active'
		  AND token <> ''
	`
	// DISTINCT deduplicates historical rows where rotated installations reuse token.

	rows, err := r.db.Query(ctx, query, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	tokens := make([]string, 0)
	for rows.Next() {
		var token string
		if err := rows.Scan(&token); err != nil {
			return nil, err
		}
		tokens = append(tokens, token)
	}

	if err := rows.Err(); err != nil {
		return nil, err
	}

	return tokens, nil
}

func (r *NotificationEndpointRepository) MarkTokenInvalid(ctx context.Context, token, errorMessage string) error {
	query := `
		UPDATE user_notification_endpoints
		SET status = 'invalid',
		    failure_count = failure_count + 1,
		    last_error = $2,
		    last_validated_at = NOW(),
		    updated_at = NOW()
		WHERE token = $1
	`
	// We keep invalid tokens for diagnostics and churn analysis instead of hard-deleting.

	if _, err := r.db.Exec(ctx, query, token, errorMessage); err != nil {
		return fmt.Errorf("failed to mark token invalid: %w", err)
	}

	return nil
}

func (r *NotificationEndpointRepository) MarkTokenDelivered(ctx context.Context, token string) error {
	query := `
		UPDATE user_notification_endpoints
		SET status = 'active',
		    failure_count = 0,
		    last_error = NULL,
		    last_seen_at = NOW(),
		    last_validated_at = NOW(),
		    updated_at = NOW()
		WHERE token = $1
	`
	// Successful delivery resets failure counters so transient provider outages do
	// not permanently suppress a healthy endpoint.

	if _, err := r.db.Exec(ctx, query, token); err != nil {
		return fmt.Errorf("failed to mark token delivered: %w", err)
	}

	return nil
}
