package repository

import (
	"context"
	"fmt"

	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/util"
	"github.com/jackc/pgx/v5/pgxpool"
)

// NotificationRepository manages user-facing notification records in PostgreSQL.
// Each notification is linked to an alert and a user, and supports read/unread tracking
// and delivery status across push, email, and SMS channels.
type NotificationRepository struct {
	db *pgxpool.Pool
}

// NewNotificationRepository returns a NotificationRepository backed by the given connection pool.
func NewNotificationRepository(db *pgxpool.Pool) *NotificationRepository {
	return &NotificationRepository{db: db}
}

// CreateNotification inserts a new notification and populates its generated ID.
func (r *NotificationRepository) CreateNotification(ctx context.Context, notification *model.Notification) error {
	log := util.GetLogger()

	query := `INSERT INTO notifications (alert_id, user_id, channel, status) VALUES ($1, $2, $3, $4) RETURNING id`
	var id string
	err := r.db.QueryRow(ctx, query, notification.AlertID, notification.UserID, notification.Channel, notification.Status).Scan(&id)
	if err != nil {
		log.Error().Err(err).Msg("Failed to create notification")
		return err
	}
	notification.ID = id
	return nil
}

// UpdateNotificationStatus sets the delivery status of the given notification.
func (r *NotificationRepository) UpdateNotificationStatus(ctx context.Context, notificationID string, notificationStatus model.NotificationStatus) error {
	log := util.GetLogger()

	query := `UPDATE notifications SET status = $1 WHERE id = $2`
	_, err := r.db.Exec(ctx, query, string(notificationStatus), notificationID)
	if err != nil {
		log.Error().Err(err).Str("id", notificationID).Str("status", string(notificationStatus)).Msg("Failed to update notification status")
		return err
	}
	return nil
}

// FindNotificationByID returns the notification matching the given ID.
func (r *NotificationRepository) FindNotificationByID(ctx context.Context, notificationID string) (*model.Notification, error) {
	log := util.GetLogger()

	query := `SELECT id, alert_id, user_id, channel, status, is_read, error_message, sent_at, created_at FROM notifications WHERE id = $1`
	var notification model.Notification
	var errorMessage *string
	err := r.db.QueryRow(ctx, query, notificationID).Scan(&notification.ID, &notification.AlertID, &notification.UserID, &notification.Channel, &notification.Status, &notification.IsRead, &errorMessage, &notification.SentAt, &notification.CreatedAt)
	if err != nil {
		log.Warn().Err(err).Str("id", notificationID).Msg("Failed to find notification")
		return nil, err
	}
	if errorMessage != nil {
		notification.ErrorMessage = *errorMessage
	}
	return &notification, nil
}

// FindNotificationsRecent returns the most recent notifications up to the given limit.
func (r *NotificationRepository) FindNotificationsRecent(ctx context.Context, limit int) ([]model.Notification, error) {
	log := util.GetLogger()

	query := `SELECT id, alert_id, user_id, channel, status, is_read, error_message, sent_at, created_at FROM notifications ORDER BY created_at DESC LIMIT $1`

	rows, err := r.db.Query(ctx, query, limit)
	if err != nil {
		log.Error().Err(err).Int("limit", limit).Msg("Failed to query recent notifications")
		return nil, fmt.Errorf("failed to query notifications: %w", err)
	}
	defer rows.Close()

	var notifications []model.Notification
	for rows.Next() {
		var notification model.Notification
		var errorMessage *string

		err := rows.Scan(
			&notification.ID,
			&notification.AlertID,
			&notification.UserID,
			&notification.Channel,
			&notification.Status,
			&notification.IsRead,
			&errorMessage,
			&notification.SentAt,
			&notification.CreatedAt,
		)
		if err != nil {
			log.Error().Err(err).Msg("Failed to scan notification")
			return nil, fmt.Errorf("failed to scan notification: %w", err)
		}
		if errorMessage != nil {
			notification.ErrorMessage = *errorMessage
		}

		notifications = append(notifications, notification)
	}

	return notifications, nil
}

// HasNotification reports whether a notification already exists for the given alert-user pair.
func (r *NotificationRepository) HasNotification(ctx context.Context, alertID, userID string) (bool, error) {
	var count int
	query := `SELECT COUNT(*) FROM notifications WHERE alert_id = $1 AND user_id = $2`
	err := r.db.QueryRow(ctx, query, alertID, userID).Scan(&count)
	if err != nil {
		return false, err
	}
	return count > 0, nil
}

// FindNotificationByUserID returns all notifications for the given user ID, newest first.
func (r *NotificationRepository) FindNotificationByUserID(ctx context.Context, userID string) ([]model.Notification, error) {
	log := util.GetLogger()

	query := `SELECT id, alert_id, user_id, channel, status, is_read, error_message, sent_at, created_at FROM notifications WHERE user_id = $1 ORDER BY created_at DESC`

	rows, err := r.db.Query(ctx, query, userID)
	if err != nil {
		log.Error().Err(err).Str("user_id", userID).Msg("Failed to query notifications by user")
		return nil, fmt.Errorf("failed to query notifications from user_id: %w", err)
	}
	defer rows.Close()

	var notifications []model.Notification
	for rows.Next() {
		var notification model.Notification
		var errorMessage *string

		err := rows.Scan(
			&notification.ID,
			&notification.AlertID,
			&notification.UserID,
			&notification.Channel,
			&notification.Status,
			&notification.IsRead,
			&errorMessage,
			&notification.SentAt,
			&notification.CreatedAt,
		)
		if err != nil {
			log.Error().Err(err).Msg("Failed to scan notification")
			return nil, fmt.Errorf("failed to scan notification: %w", err)
		}
		if errorMessage != nil {
			notification.ErrorMessage = *errorMessage
		}

		notifications = append(notifications, notification)
	}

	return notifications, nil
}

// FindNotificationsWithAlertByUserID returns notifications joined with their associated alert details.
func (r *NotificationRepository) FindNotificationsWithAlertByUserID(ctx context.Context, userID string) ([]model.NotificationWithAlert, error) {
	log := util.GetLogger()

	query := `
		SELECT 
			n.id, n.alert_id, n.user_id, n.channel, n.status, n.is_read, n.error_message, n.sent_at, n.created_at,
			a.id, a.event, a.severity, a.source, a.message, a.status, a.metadata, a.created_at, a.updated_at,
			ST_Y(a.location::geometry) as lat, ST_X(a.location::geometry) as lng
		FROM notifications n
		JOIN alerts a ON n.alert_id = a.id
		WHERE n.user_id = $1
		ORDER BY n.created_at DESC
	`

	rows, err := r.db.Query(ctx, query, userID)
	if err != nil {
		log.Error().Err(err).Str("user_id", userID).Msg("Failed to query notifications with alerts")
		return nil, fmt.Errorf("failed to query notifications with alerts: %w", err)
	}
	defer rows.Close()

	var results []model.NotificationWithAlert
	for rows.Next() {
		var nwa model.NotificationWithAlert
		var alert model.Alert
		var lat, lng float64
		var errorMessage *string // Nullable field

		err := rows.Scan(
			&nwa.ID, &nwa.AlertID, &nwa.UserID, &nwa.Channel, &nwa.Status, &nwa.IsRead, &errorMessage, &nwa.SentAt, &nwa.CreatedAt,
			&alert.ID, &alert.Event, &alert.Severity, &alert.Source, &alert.Message, &alert.Status, &alert.Metadata, &alert.CreatedAt, &alert.UpdatedAt,
			&lat, &lng,
		)
		if err != nil {
			log.Error().Err(err).Msg("Failed to scan notification with alert")
			return nil, fmt.Errorf("failed to scan notification with alert: %w", err)
		}

		// Handle nullable error_message
		if errorMessage != nil {
			nwa.ErrorMessage = *errorMessage
		}

		alert.Location = &model.Location{Latitude: lat, Longitude: lng}
		nwa.Alert = &alert
		results = append(results, nwa)
	}

	return results, nil
}

// MarkAsRead marks a single notification as read.
func (r *NotificationRepository) MarkAsRead(ctx context.Context, notificationID string) error {
	log := util.GetLogger()

	query := `UPDATE notifications SET is_read = TRUE WHERE id = $1`
	_, err := r.db.Exec(ctx, query, notificationID)
	if err != nil {
		log.Error().Err(err).Str("id", notificationID).Msg("Failed to mark notification as read")
		return err
	}
	return nil
}

// MarkAllAsReadByUserID marks every unread notification for the given user as read.
func (r *NotificationRepository) MarkAllAsReadByUserID(ctx context.Context, userID string) error {
	log := util.GetLogger()

	query := `UPDATE notifications SET is_read = TRUE WHERE user_id = $1 AND is_read = FALSE`
	_, err := r.db.Exec(ctx, query, userID)
	if err != nil {
		log.Error().Err(err).Str("user_id", userID).Msg("Failed to mark all notifications as read")
		return err
	}
	return nil
}

// CountUnreadByUserID returns the number of unread notifications for the given user ID.
func (r *NotificationRepository) CountUnreadByUserID(ctx context.Context, userID string) (int, error) {
	var count int
	query := `SELECT COUNT(*) FROM notifications WHERE user_id = $1 AND is_read = FALSE`
	err := r.db.QueryRow(ctx, query, userID).Scan(&count)
	if err != nil {
		return 0, err
	}
	return count, nil
}

// ============================================================================
// Firebase UID-based methods (resolve firebase_uid -> user_id internally)
// ============================================================================

// FindNotificationsWithAlertByFirebaseUID returns notifications with alert details,
// resolving the user via their Firebase UID by joining the users table.
func (r *NotificationRepository) FindNotificationsWithAlertByFirebaseUID(ctx context.Context, firebaseUID string) ([]model.NotificationWithAlert, error) {
	log := util.GetLogger()

	query := `
		SELECT 
			n.id, n.alert_id, n.user_id, n.channel, n.status, n.is_read, n.error_message, n.sent_at, n.created_at,
			a.id, a.event, a.severity, a.source, a.message, a.status, a.metadata, a.created_at, a.updated_at,
			ST_Y(a.location::geometry) as lat, ST_X(a.location::geometry) as lng
		FROM notifications n
		JOIN alerts a ON n.alert_id = a.id
		JOIN users u ON n.user_id = u.id
		WHERE u.firebase_uid = $1
		ORDER BY n.created_at DESC
	`

	rows, err := r.db.Query(ctx, query, firebaseUID)
	if err != nil {
		log.Error().Err(err).Str("firebase_uid", firebaseUID).Msg("Failed to query notifications with alerts by firebase_uid")
		return nil, fmt.Errorf("failed to query notifications with alerts: %w", err)
	}
	defer rows.Close()

	var results []model.NotificationWithAlert
	for rows.Next() {
		var nwa model.NotificationWithAlert
		var alert model.Alert
		var lat, lng float64
		var errorMessage *string // Nullable field

		err := rows.Scan(
			&nwa.ID, &nwa.AlertID, &nwa.UserID, &nwa.Channel, &nwa.Status, &nwa.IsRead, &errorMessage, &nwa.SentAt, &nwa.CreatedAt,
			&alert.ID, &alert.Event, &alert.Severity, &alert.Source, &alert.Message, &alert.Status, &alert.Metadata, &alert.CreatedAt, &alert.UpdatedAt,
			&lat, &lng,
		)
		if err != nil {
			log.Error().Err(err).Msg("Failed to scan notification with alert")
			return nil, fmt.Errorf("failed to scan notification with alert: %w", err)
		}

		// Handle nullable error_message
		if errorMessage != nil {
			nwa.ErrorMessage = *errorMessage
		}

		alert.Location = &model.Location{Latitude: lat, Longitude: lng}
		nwa.Alert = &alert
		results = append(results, nwa)
	}

	return results, nil
}

// MarkAllAsReadByFirebaseUID marks all unread notifications as read for the user
// identified by Firebase UID.
func (r *NotificationRepository) MarkAllAsReadByFirebaseUID(ctx context.Context, firebaseUID string) error {
	log := util.GetLogger()

	query := `
		UPDATE notifications SET is_read = TRUE 
		WHERE user_id = (SELECT id FROM users WHERE firebase_uid = $1) 
		AND is_read = FALSE
	`
	_, err := r.db.Exec(ctx, query, firebaseUID)
	if err != nil {
		log.Error().Err(err).Str("firebase_uid", firebaseUID).Msg("Failed to mark all notifications as read")
		return err
	}
	return nil
}

// CountUnreadByFirebaseUID returns the number of unread notifications for the user
// identified by Firebase UID.
func (r *NotificationRepository) CountUnreadByFirebaseUID(ctx context.Context, firebaseUID string) (int, error) {
	var count int
	query := `
		SELECT COUNT(*) FROM notifications 
		WHERE user_id = (SELECT id FROM users WHERE firebase_uid = $1) 
		AND is_read = FALSE
	`
	err := r.db.QueryRow(ctx, query, firebaseUID).Scan(&count)
	if err != nil {
		return 0, err
	}
	return count, nil
}
