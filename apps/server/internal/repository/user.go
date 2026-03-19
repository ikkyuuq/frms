// Package repository provides PostgreSQL-backed data access for the FRMS server.
package repository

import (
	"context"
	"time"

	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/util"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

// UserRepository manages user records in PostgreSQL, including profile data,
// geographic location (PostGIS), notification preferences, and role management.
type UserRepository struct {
	db *pgxpool.Pool
}

// NewUserRepository returns a UserRepository backed by the given connection pool.
func NewUserRepository(db *pgxpool.Pool) *UserRepository {
	return &UserRepository{db: db}
}

// userSelectCols is the canonical column list for user queries.
// Location is extracted via PostGIS ST_Y/ST_X from the geography column.
const userSelectCols = `
	id,
	firebase_uid,
	email,
	password_hash,
	display_name,
	photo_url,
	role,
	phone_number,
	country_code,
	provider,
	verified,
	is_active,
	ST_Y(location) as latitude,
	ST_X(location) as longitude,
	notify_radius_km,
	min_alert_severity,
	push_enabled,
	email_enabled,
	sms_enabled,
	last_login_at,
	created_at,
	updated_at
`

// scanUserRow scans a single database row into a model.User, handling nullable columns.
func scanUserRow(scanner interface{ Scan(dest ...any) error }) (*model.User, error) {
	user := &model.User{}
	var firebaseUID, phoneNumber, countryCode, provider, photoURL *string
	var latitude, longitude *float64
	var minAlertSeverity *string
	var lastLoginAt *time.Time
	err := scanner.Scan(
		&user.ID, &firebaseUID, &user.Email, &user.PasswordHash, &user.DisplayName, &photoURL,
		&user.Role, &phoneNumber, &countryCode, &provider, &user.Verified, &user.IsActive,
		&latitude, &longitude,
		&user.NotifyRadiusKm, &minAlertSeverity, &user.PushEnabled, &user.EmailEnabled, &user.SMSEnabled, &lastLoginAt,
		&user.CreatedAt, &user.UpdatedAt,
	)
	if err != nil {
		return nil, err
	}
	if firebaseUID != nil {
		user.FirebaseUID = *firebaseUID
	}
	if phoneNumber != nil {
		user.PhoneNumber = *phoneNumber
	}
	if countryCode != nil {
		user.CountryCode = *countryCode
	}
	if provider != nil {
		user.Provider = *provider
	}
	if photoURL != nil {
		user.PhotoURL = *photoURL
	}
	user.Latitude = latitude
	user.Longitude = longitude
	if minAlertSeverity != nil {
		user.MinAlertSeverity = *minAlertSeverity
	}
	user.LastLoginAt = lastLoginAt
	return user, nil
}

// Create inserts a new user record and populates the returned ID, CreatedAt, and IsActive fields.
func (r *UserRepository) Create(ctx context.Context, user *model.User) error {
	log := util.GetLogger()

	query := `
	INSERT INTO users (firebase_uid, email, password_hash, display_name, photo_url, phone_number, country_code, provider, verified, role, is_active)
	VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, TRUE)
	RETURNING id, created_at
	`
	err := r.db.QueryRow(ctx, query,
		user.FirebaseUID, user.Email, user.PasswordHash, user.DisplayName, user.PhotoURL,
		user.PhoneNumber, user.CountryCode, user.Provider, user.Verified,
		user.Role,
	).Scan(&user.ID, &user.CreatedAt)
	if err != nil {
		log.Error().Err(err).Str("email", user.Email).Msg("Failed to create user")
		return err
	}
	user.IsActive = true
	return nil
}

// Update modifies an existing user's profile fields and refreshes updated_at.
func (r *UserRepository) Update(ctx context.Context, user *model.User) error {
	log := util.GetLogger()

	query := `
	UPDATE users SET
		firebase_uid = $2, email = $3, password_hash = $4, display_name = $5, photo_url = $6,
		role = $7, phone_number = $8, country_code = $9,
		provider = $10, verified = $11, is_active = $12, updated_at = NOW()
	WHERE id = $1
	RETURNING updated_at
	`
	err := r.db.QueryRow(ctx, query,
		user.ID, user.FirebaseUID, user.Email, user.PasswordHash, user.DisplayName, user.PhotoURL,
		user.Role, user.PhoneNumber, user.CountryCode,
		user.Provider, user.Verified, user.IsActive,
	).Scan(&user.UpdatedAt)
	if err != nil {
		log.Error().Err(err).Str("user_id", user.ID).Msg("Failed to update user")
		return err
	}
	return nil
}

// FindByID returns the user matching the given internal database ID.
func (r *UserRepository) FindByID(ctx context.Context, id string) (*model.User, error) {
	log := util.GetLogger()
	query := `SELECT ` + userSelectCols + ` FROM users WHERE id = $1`
	user, err := scanUserRow(r.db.QueryRow(ctx, query, id))
	if err != nil {
		log.Warn().Err(err).Str("user_id", id).Msg("Failed to find user by ID")
		return nil, err
	}
	return user, nil
}

// FindByEmail returns the user matching the given email address.
func (r *UserRepository) FindByEmail(ctx context.Context, email string) (*model.User, error) {
	log := util.GetLogger()
	query := `SELECT ` + userSelectCols + ` FROM users WHERE email = $1`
	user, err := scanUserRow(r.db.QueryRow(ctx, query, email))
	if err != nil {
		log.Warn().Err(err).Str("email", email).Msg("Failed to find user by email")
		return nil, err
	}
	return user, nil
}

// FindByFirebaseUID returns the user matching the given Firebase UID.
func (r *UserRepository) FindByFirebaseUID(ctx context.Context, uid string) (*model.User, error) {
	log := util.GetLogger()
	query := `SELECT ` + userSelectCols + ` FROM users WHERE firebase_uid = $1`
	user, err := scanUserRow(r.db.QueryRow(ctx, query, uid))
	if err != nil {
		log.Warn().Err(err).Str("firebase_uid", uid).Msg("Failed to find user by Firebase UID")
		return nil, err
	}
	return user, nil
}

// FindInRadius returns active users within the given geographic radius of location.
// The Haversine formula computes great-circle distance in kilometres.
// The effective radius is the minimum of the caller-supplied radius and each user's notify_radius_km.
// Users with a NULL location are always included (assumed to accept all notifications).
func (r *UserRepository) FindInRadius(ctx context.Context, location *model.Location, radius float64) ([]*model.User, error) {
	log := util.GetLogger()

	query := `
	SELECT DISTINCT
		u.id, u.email, u.country_code, u.phone_number, u.role, u.display_name, u.provider,
		u.push_enabled, u.email_enabled, u.min_alert_severity, u.verified
	FROM users u
	WHERE u.is_active = TRUE
		AND (
			u.location IS NULL
			OR (
				(
					6371 * ACOS(
						LEAST(
							1.0,
							GREATEST(
								-1.0,
								COS(RADIANS($1)) * COS(RADIANS(ST_Y(u.location))) * COS(RADIANS(ST_X(u.location)) - RADIANS($2)) +
								SIN(RADIANS($1)) * SIN(RADIANS(ST_Y(u.location)))
							)
						)
					)
				) <= LEAST($3, u.notify_radius_km)
			)
		)
	`

	rows, err := r.db.Query(ctx, query, location.Latitude, location.Longitude, radius)
	if err != nil {
		log.Error().Err(err).Msg("Failed to find users in radius")
		return nil, err
	}
	defer rows.Close()

	users := make([]*model.User, 0)
	for rows.Next() {
		user := &model.User{}
		var provider, countryCode, phoneNumber *string
		err := rows.Scan(
			&user.ID, &user.Email, &countryCode, &phoneNumber,
			&user.Role, &user.DisplayName, &provider,
			&user.PushEnabled, &user.EmailEnabled, &user.MinAlertSeverity,
			&user.Verified,
		)
		if err != nil {
			log.Error().Err(err).Msg("Failed to scan user row")
			return nil, err
		}
		if provider != nil {
			user.Provider = *provider
		}
		if countryCode != nil {
			user.CountryCode = *countryCode
		}
		if phoneNumber != nil {
			user.PhoneNumber = *phoneNumber
		}
		users = append(users, user)
	}
	return users, rows.Err()
}

// FindPreferencesByFirebaseUID returns the notification preferences for the user
// identified by the given Firebase UID.
func (r *UserRepository) FindPreferencesByFirebaseUID(ctx context.Context, firebaseUID string) (*model.NotificationPreference, error) {
	log := util.GetLogger()

	query := `
	SELECT u.id, u.display_name, u.email, u.verified, u.email_enabled, u.push_enabled, u.min_alert_severity, u.notify_radius_km
	FROM users u WHERE u.firebase_uid = $1
	`
	pref := &model.NotificationPreference{}
	err := r.db.QueryRow(ctx, query, firebaseUID).Scan(
		&pref.UserID, &pref.DisplayName, &pref.Email, &pref.EmailVerified,
		&pref.Notifications.EmailEnabled, &pref.Notifications.PushEnabled,
		&pref.AlertSeverity, &pref.NotifyRadius,
	)
	if err != nil {
		log.Warn().Err(err).Str("firebase_uid", firebaseUID).Msg("Failed to find user preferences")
		return nil, err
	}
	return pref, nil
}

// UpsertLocation updates the user's geographic location using PostGIS (SRID 4326 / WGS-84).
func (r *UserRepository) UpsertLocation(ctx context.Context, userID string, latitude, longitude float64) error {
	log := util.GetLogger()
	_, err := r.db.Exec(ctx,
		`UPDATE users SET location = ST_SetSRID(ST_MakePoint($2, $1), 4326), updated_at = NOW() WHERE id = $3`,
		latitude, longitude, userID,
	)
	if err != nil {
		log.Error().Err(err).Str("user_id", userID).Msg("Failed to update user location")
	}
	return err
}

// UpsertNotificationChannelPreferences updates push and email notification toggles for the user.
// SMS is explicitly disabled.
func (r *UserRepository) UpsertNotificationChannelPreferences(ctx context.Context, userID string, pushEnabled, emailEnabled bool) error {
	log := util.GetLogger()
	_, err := r.db.Exec(ctx,
		`UPDATE users SET push_enabled = $1, email_enabled = $2, sms_enabled = FALSE, updated_at = NOW() WHERE id = $3`,
		pushEnabled, emailEnabled, userID,
	)
	if err != nil {
		log.Error().Err(err).Str("user_id", userID).Msg("Failed to update notification channel prefs")
	}
	return err
}

// UpsertNotifyRadiusPreferences updates the user's preferred alert notification radius in kilometres.
func (r *UserRepository) UpsertNotifyRadiusPreferences(ctx context.Context, userID string, radius float64) error {
	log := util.GetLogger()
	_, err := r.db.Exec(ctx,
		`UPDATE users SET notify_radius_km = $1, updated_at = NOW() WHERE id = $2`,
		radius, userID,
	)
	if err != nil {
		log.Error().Err(err).Str("user_id", userID).Msg("Failed to update notify radius")
	}
	return err
}

// UpsertNotificationPreferences updates all notification-related preferences in a single call:
// radius, minimum alert severity, email toggle, and push toggle. SMS is disabled.
func (r *UserRepository) UpsertNotificationPreferences(ctx context.Context, userID string, radius float64, severity string, email, push bool) error {
	log := util.GetLogger()
	_, err := r.db.Exec(ctx,
		`UPDATE users SET notify_radius_km = $1, min_alert_severity = $2, email_enabled = $3, sms_enabled = FALSE, push_enabled = $4, updated_at = NOW() WHERE id = $5`,
		radius, severity, email, push, userID,
	)
	if err != nil {
		log.Error().Err(err).Str("user_id", userID).Msg("Failed to update notification preferences")
	}
	return err
}

// FindByRole returns all active users that have the specified role.
func (r *UserRepository) FindByRole(ctx context.Context, role string) ([]*model.User, error) {
	log := util.GetLogger()
	query := `
	SELECT DISTINCT u.id, u.email, u.country_code, u.phone_number, u.role
	FROM users u WHERE u.role = $1 AND u.is_active = TRUE
	`
	rows, err := r.db.Query(ctx, query, role)
	if err != nil {
		log.Error().Err(err).Str("role", role).Msg("Failed to find users by role")
		return nil, err
	}
	defer rows.Close()

	users := make([]*model.User, 0)
	for rows.Next() {
		user := &model.User{}
		var countryCode, phoneNumber *string
		if err := rows.Scan(&user.ID, &user.Email, &countryCode, &phoneNumber, &user.Role); err != nil {
			log.Error().Err(err).Msg("Failed to scan user row")
			return nil, err
		}
		if countryCode != nil {
			user.CountryCode = *countryCode
		}
		if phoneNumber != nil {
			user.PhoneNumber = *phoneNumber
		}
		users = append(users, user)
	}
	return users, rows.Err()
}

// UpdateRole updates only the user's role field.
func (r *UserRepository) UpdateRole(ctx context.Context, userID string, role model.UserRole) error {
	log := util.GetLogger()

	_, err := r.db.Exec(ctx,
		`UPDATE users SET role = $1, updated_at = NOW() WHERE id = $2`,
		role, userID,
	)
	if err != nil {
		log.Error().Err(err).Str("user_id", userID).Str("role", string(role)).Msg("Failed to update user role")
	}
	return err
}

// UpdateRoleTx updates user role within a transaction.
func (r *UserRepository) UpdateRoleTx(ctx context.Context, tx pgx.Tx, userID string, role model.UserRole) error {
	_, err := tx.Exec(ctx,
		`UPDATE users SET role = $1, updated_at = NOW() WHERE id = $2`,
		role, userID,
	)
	return err
}
