package repository

import (
	"context"
	"errors"

	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/util"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

// AuthorityRepository manages emergency response authorities in PostgreSQL.
// Each authority has a geographic center and response radius used for coverage-based
// team and emergency routing. Authorities support soft delete via is_active.
type AuthorityRepository struct {
	db *pgxpool.Pool
}

// NewAuthorityRepository returns an AuthorityRepository backed by the given connection pool.
func NewAuthorityRepository(db *pgxpool.Pool) *AuthorityRepository {
	return &AuthorityRepository{db: db}
}

// authoritySelectCols is the canonical column list for authority queries.
const authoritySelectCols = `
	a.id, a.name, a.description, a.admin_user_id,
	a.center_latitude, a.center_longitude, a.response_radius_km,
	a.contact_email, a.contact_phone, a.is_active,
	a.created_at, a.updated_at
`

// scanAuthority scans a database row into model.Authority, handling nullable fields.
func scanAuthority(scanner interface{ Scan(dest ...any) error }) (*model.Authority, error) {
	a := &model.Authority{}
	var adminUserID *string
	var centerLat, centerLon *float64
	var contactEmail, contactPhone *string
	var description *string

	err := scanner.Scan(
		&a.ID, &a.Name, &description, &adminUserID,
		&centerLat, &centerLon, &a.ResponseRadiusKm,
		&contactEmail, &contactPhone, &a.IsActive,
		&a.CreatedAt, &a.UpdatedAt,
	)
	if err != nil {
		return nil, err
	}

	if description != nil {
		a.Description = *description
	}
	if adminUserID != nil {
		a.AdminUserID = adminUserID
	}
	if centerLat != nil {
		a.CenterLatitude = centerLat
	}
	if centerLon != nil {
		a.CenterLongitude = centerLon
	}
	if contactEmail != nil {
		a.ContactEmail = *contactEmail
	}
	if contactPhone != nil {
		a.ContactPhone = *contactPhone
	}

	return a, nil
}

// Create inserts a new authority and populates the returned ID, CreatedAt, and UpdatedAt.
func (r *AuthorityRepository) Create(ctx context.Context, authority *model.Authority) error {
	log := util.GetLogger()

	query := `
		INSERT INTO authorities (name, description, admin_user_id, center_latitude, center_longitude, response_radius_km, contact_email, contact_phone)
		VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
		RETURNING id, created_at, updated_at
	`
	err := r.db.QueryRow(ctx, query,
		authority.Name, authority.Description, authority.AdminUserID,
		authority.CenterLatitude, authority.CenterLongitude, authority.ResponseRadiusKm,
		authority.ContactEmail, authority.ContactPhone,
	).Scan(&authority.ID, &authority.CreatedAt, &authority.UpdatedAt)
	if err != nil {
		log.Error().Err(err).Str("name", authority.Name).Msg("Failed to create authority")
		return err
	}
	return nil
}

// FindByID returns the authority matching the given ID.
func (r *AuthorityRepository) FindByID(ctx context.Context, id string) (*model.Authority, error) {
	log := util.GetLogger()

	query := `SELECT ` + authoritySelectCols + ` FROM authorities a WHERE a.id = $1`
	authority, err := scanAuthority(r.db.QueryRow(ctx, query, id))
	if err != nil {
		log.Error().Err(err).Str("id", id).Msg("Failed to find authority")
		return nil, err
	}
	return authority, nil
}

// FindAll returns all authorities ordered by creation date descending.
// When activeOnly is true, soft-deleted authorities are excluded.
func (r *AuthorityRepository) FindAll(ctx context.Context, activeOnly bool) ([]model.Authority, error) {
	log := util.GetLogger()

	query := `SELECT ` + authoritySelectCols + ` FROM authorities a`
	if activeOnly {
		query += ` WHERE a.is_active = TRUE`
	}
	query += ` ORDER BY a.created_at DESC`

	rows, err := r.db.Query(ctx, query)
	if err != nil {
		log.Error().Err(err).Msg("Failed to find authorities")
		return nil, err
	}
	defer rows.Close()

	var authorities []model.Authority
	for rows.Next() {
		a, err := scanAuthority(rows)
		if err != nil {
			log.Error().Err(err).Msg("Failed to scan authority row")
			continue
		}
		authorities = append(authorities, *a)
	}
	return authorities, rows.Err()
}

// FindByAdminUser returns the single active authority managed by the given admin user,
// or nil if none exists.
func (r *AuthorityRepository) FindByAdminUser(ctx context.Context, adminUserID string) (*model.Authority, error) {
	log := util.GetLogger()

	query := `SELECT ` + authoritySelectCols + ` FROM authorities a WHERE a.admin_user_id = $1 AND a.is_active = TRUE`
	authority, err := scanAuthority(r.db.QueryRow(ctx, query, adminUserID))
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return nil, nil
		}
		log.Error().Err(err).Str("admin_user_id", adminUserID).Msg("Failed to find authority by admin")
		return nil, err
	}
	return authority, nil
}

// FindAllByAdminUser returns all active authorities managed by the given admin user.
func (r *AuthorityRepository) FindAllByAdminUser(ctx context.Context, adminUserID string) ([]model.Authority, error) {
	log := util.GetLogger()

	query := `
		SELECT ` + authoritySelectCols + `
		FROM authorities a
		WHERE a.admin_user_id = $1
		  AND a.is_active = TRUE
		ORDER BY a.name ASC
	`

	rows, err := r.db.Query(ctx, query, adminUserID)
	if err != nil {
		log.Error().Err(err).Str("admin_user_id", adminUserID).Msg("Failed to find authorities by admin")
		return nil, err
	}
	defer rows.Close()

	authorities := make([]model.Authority, 0)
	for rows.Next() {
		authority, err := scanAuthority(rows)
		if err != nil {
			log.Error().Err(err).Str("admin_user_id", adminUserID).Msg("Failed to scan authority row")
			continue
		}
		authorities = append(authorities, *authority)
	}

	if err := rows.Err(); err != nil {
		return nil, err
	}

	return authorities, nil
}

// Update modifies an existing authority's fields and refreshes updated_at.
func (r *AuthorityRepository) Update(ctx context.Context, authority *model.Authority) error {
	log := util.GetLogger()

	query := `
		UPDATE authorities SET
			name = $2, description = $3, admin_user_id = $4,
			center_latitude = $5, center_longitude = $6, response_radius_km = $7,
			contact_email = $8, contact_phone = $9, is_active = $10, updated_at = NOW()
		WHERE id = $1
		RETURNING updated_at
	`
	err := r.db.QueryRow(ctx, query,
		authority.ID, authority.Name, authority.Description, authority.AdminUserID,
		authority.CenterLatitude, authority.CenterLongitude, authority.ResponseRadiusKm,
		authority.ContactEmail, authority.ContactPhone, authority.IsActive,
	).Scan(&authority.UpdatedAt)
	if err != nil {
		log.Error().Err(err).Str("id", authority.ID).Msg("Failed to update authority")
		return err
	}
	return nil
}

// Delete soft-deactivates the authority by setting is_active to FALSE.
func (r *AuthorityRepository) Delete(ctx context.Context, id string) error {
	log := util.GetLogger()

	// Soft delete - just mark as inactive
	_, err := r.db.Exec(ctx,
		`UPDATE authorities SET is_active = FALSE, updated_at = NOW() WHERE id = $1`,
		id,
	)
	if err != nil {
		log.Error().Err(err).Str("id", id).Msg("Failed to delete authority")
	}
	return err
}

// AssignEmergency links an emergency to an authority via an upsert on the
// emergency_authority_assignments table. Repeated calls refresh the assigned_by and assigned_at.
func (r *AuthorityRepository) AssignEmergency(ctx context.Context, emergencyID, authorityID string, assignedBy *string) error {
	log := util.GetLogger()

	query := `
		INSERT INTO emergency_authority_assignments (emergency_id, authority_id, assigned_by, is_active)
		VALUES ($1, $2, $3, TRUE)
		ON CONFLICT (emergency_id, authority_id) DO UPDATE SET
			assigned_by = $3, assigned_at = NOW(), is_active = TRUE
	`
	_, err := r.db.Exec(ctx, query, emergencyID, authorityID, assignedBy)
	if err != nil {
		log.Error().Err(err).
			Str("emergency_id", emergencyID).
			Str("authority_id", authorityID).
			Msg("Failed to assign emergency to authority")
		return err
	}
	return nil
}

// GetEmergencyAuthority returns the active authority assigned to the given emergency,
// or nil if no active assignment exists.
func (r *AuthorityRepository) GetEmergencyAuthority(ctx context.Context, emergencyID string) (*model.Authority, error) {
	log := util.GetLogger()

	query := `
		SELECT ` + authoritySelectCols + `
		FROM authorities a
		JOIN emergency_authority_assignments eaa ON eaa.authority_id = a.id
		WHERE eaa.emergency_id = $1 AND eaa.is_active = TRUE AND a.is_active = TRUE
		LIMIT 1
	`
	authority, err := scanAuthority(r.db.QueryRow(ctx, query, emergencyID))
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return nil, nil
		}
		log.Error().Err(err).Str("emergency_id", emergencyID).Msg("Failed to get emergency authority")
		return nil, err
	}
	return authority, nil
}

// FindEmergenciesByAuthority returns up to 100 emergencies actively assigned to the given authority,
// ordered newest-first.
func (r *AuthorityRepository) FindEmergenciesByAuthority(ctx context.Context, authorityID string) ([]model.Emergency, error) {
	log := util.GetLogger()

	query := `
		SELECT e.id, e.requester_id, e.alert_id, e.type, e.priority,
			e.number_of_people, ST_X(e.location) AS longitude, ST_Y(e.location) AS latitude,
			e.message, e.status,
			e.accepted_by_user, e.accepted_at,
			e.assigned_by_user, e.assigned_at,
			e.dispatched_at, e.resolved_at, e.resolution_notes,
			e.created_at, e.updated_at, e.expires_at
		FROM emergencies e
		JOIN emergency_authority_assignments eaa ON eaa.emergency_id = e.id
		WHERE eaa.authority_id = $1 AND eaa.is_active = TRUE
		ORDER BY e.created_at DESC
		LIMIT 100
	`
	rows, err := r.db.Query(ctx, query, authorityID)
	if err != nil {
		log.Error().Err(err).Str("authority_id", authorityID).Msg("Failed to find emergencies by authority")
		return nil, err
	}
	defer rows.Close()

	var emergencies []model.Emergency
	for rows.Next() {
		e := &model.Emergency{Location: &model.Location{}}
		if err := rows.Scan(
			&e.ID, &e.RequesterID, &e.AlertID, &e.EmergencyType, &e.Priority,
			&e.NumberOfPeople, &e.Location.Longitude, &e.Location.Latitude,
			&e.Message, &e.Status,
			&e.AcceptedByUser, &e.AcceptedAt,
			&e.AssignedByUser, &e.AssignedAt,
			&e.DispatchedAt, &e.ResolvedAt, &e.ResolutionNotes,
			&e.CreatedAt, &e.UpdatedAt, &e.ExpiresAt,
		); err != nil {
			log.Error().Err(err).Msg("Failed to scan emergency row")
			continue
		}
		emergencies = append(emergencies, *e)
	}
	return emergencies, rows.Err()
}
