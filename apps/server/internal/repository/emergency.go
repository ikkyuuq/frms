package repository

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"time"

	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/util"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

// EmergencyRepository manages the full lifecycle of emergency requests in PostgreSQL.
// This includes creation, multi-team assignments, status transitions (accept/assign/dispatch/resolve/cancel),
// audit event logging, dashboard statistics, and automatic expiry detection.
type EmergencyRepository struct {
	db *pgxpool.Pool
}

// NewEmergencyRepository returns an EmergencyRepository backed by the given connection pool.
func NewEmergencyRepository(db *pgxpool.Pool) *EmergencyRepository {
	return &EmergencyRepository{db: db}
}

// --- Column constants (post migration 004: no single-team columns, no on_scene) ---

// emergencySelectCols is the canonical column list for base emergency queries.
const emergencySelectCols = `
	e.id, e.requester_id, e.alert_id, e.type, e.priority,
	e.number_of_people, ST_X(e.location) AS longitude, ST_Y(e.location) AS latitude,
	e.message, e.status,
	e.authority_id,
	e.accepted_by_user, e.accepted_at,
	e.assigned_by_user, e.assigned_at,
	e.dispatched_at, e.resolved_at, e.resolution_notes,
	e.created_at, e.updated_at, e.expires_at
`

// emergencyWithNamesSelectCols extends emergencySelectCols by joining the authority name.
const emergencyWithNamesSelectCols = `
	e.id, e.requester_id, e.alert_id, e.type, e.priority,
	e.number_of_people, ST_X(e.location) AS longitude, ST_Y(e.location) AS latitude,
	e.message, e.status,
	e.authority_id,
	a.name AS authority_name,
	e.accepted_by_user, e.accepted_at,
	e.assigned_by_user, e.assigned_at,
	e.dispatched_at, e.resolved_at, e.resolution_notes,
	e.created_at, e.updated_at, e.expires_at
`

// --- Scanners ---

// scanEmergency scans a base emergency row into model.Emergency.
func scanEmergency(scanner interface{ Scan(dest ...any) error }) (*model.Emergency, error) {
	e := &model.Emergency{Location: &model.Location{}}
	err := scanner.Scan(
		&e.ID, &e.RequesterID, &e.AlertID, &e.EmergencyType, &e.Priority,
		&e.NumberOfPeople, &e.Location.Longitude, &e.Location.Latitude,
		&e.Message, &e.Status,
		&e.AuthorityID,
		&e.AcceptedByUser, &e.AcceptedAt,
		&e.AssignedByUser, &e.AssignedAt,
		&e.DispatchedAt, &e.ResolvedAt, &e.ResolutionNotes,
		&e.CreatedAt, &e.UpdatedAt, &e.ExpiresAt,
	)
	return e, err
}

// scanEmergencyWithNames scans an emergency row that includes the authority name,
// handling all nullable fields (alert_id, message, location, authority).
func scanEmergencyWithNames(scanner interface{ Scan(dest ...any) error }) (*model.Emergency, error) {
	e := &model.Emergency{}
	var authorityID, alertID, message *string
	var locationLongitude, locationLatitude *float64
	var authorityName *string

	err := scanner.Scan(
		&e.ID, &e.RequesterID, &alertID, &e.EmergencyType, &e.Priority,
		&e.NumberOfPeople, &locationLongitude, &locationLatitude,
		&message, &e.Status,
		&authorityID, &authorityName,
		&e.AcceptedByUser, &e.AcceptedAt,
		&e.AssignedByUser, &e.AssignedAt,
		&e.DispatchedAt, &e.ResolvedAt, &e.ResolutionNotes,
		&e.CreatedAt, &e.UpdatedAt, &e.ExpiresAt,
	)
	if err != nil {
		return nil, err
	}

	if locationLongitude != nil && locationLatitude != nil {
		e.Location = &model.Location{Longitude: *locationLongitude, Latitude: *locationLatitude}
	}
	if alertID != nil {
		e.AlertID = alertID
	}
	if message != nil {
		e.Message = *message
	}
	if authorityID != nil {
		e.AuthorityID = authorityID
	}
	if authorityName != nil {
		e.AuthorityName = authorityName
	}

	return e, nil
}

// --- Team Assignments ---

// LoadTeamAssignments bulk-loads team assignments for the given emergencies and
// populates each emergency's TeamAssignments field.
func (r *EmergencyRepository) LoadTeamAssignments(ctx context.Context, emergencies []model.Emergency) error {
	if len(emergencies) == 0 {
		return nil
	}

	ids := make([]string, len(emergencies))
	for i := range emergencies {
		ids[i] = emergencies[i].ID
	}

	query := `
		SELECT eta.id, eta.emergency_id, eta.team_id, t.name,
		       eta.status, eta.assigned_by, eta.assigned_at,
		       eta.accepted_by, eta.accepted_at,
		       eta.rejected_at, eta.rejection_reason
		FROM emergency_team_assignments eta
		LEFT JOIN teams t ON t.id = eta.team_id
		WHERE eta.emergency_id = ANY($1)
		ORDER BY eta.assigned_at ASC
	`
	rows, err := r.db.Query(ctx, query, ids)
	if err != nil {
		return fmt.Errorf("failed to load team assignments: %w", err)
	}
	defer rows.Close()

	assignmentMap := make(map[string][]model.TeamAssignment)
	for rows.Next() {
		var ta model.TeamAssignment
		var teamName *string
		if err := rows.Scan(
			&ta.ID, &ta.EmergencyID, &ta.TeamID, &teamName,
			&ta.Status, &ta.AssignedBy, &ta.AssignedAt,
			&ta.AcceptedBy, &ta.AcceptedAt,
			&ta.RejectedAt, &ta.RejectionReason,
		); err != nil {
			continue
		}
		if teamName != nil {
			ta.TeamName = *teamName
		}
		assignmentMap[ta.EmergencyID] = append(assignmentMap[ta.EmergencyID], ta)
	}

	for i := range emergencies {
		emergencies[i].TeamAssignments = assignmentMap[emergencies[i].ID]
	}
	return nil
}

// LoadTeamAssignmentsForOne loads team assignments for a single emergency.
func (r *EmergencyRepository) LoadTeamAssignmentsForOne(ctx context.Context, e *model.Emergency) error {
	if e == nil {
		return nil
	}
	slice := []model.Emergency{*e}
	if err := r.LoadTeamAssignments(ctx, slice); err != nil {
		return err
	}
	e.TeamAssignments = slice[0].TeamAssignments
	return nil
}

// CreateTeamAssignment inserts a new team assignment for the emergency.
// Duplicate (emergency_id, team_id) pairs are silently ignored (ON CONFLICT DO NOTHING).
func (r *EmergencyRepository) CreateTeamAssignment(ctx context.Context, emergencyID, teamID, assignerID string) error {
	query := `
		INSERT INTO emergency_team_assignments (emergency_id, team_id, assigned_by)
		VALUES ($1, $2, $3)
		ON CONFLICT (emergency_id, team_id) DO NOTHING
	`
	_, err := r.db.Exec(ctx, query, emergencyID, teamID, assignerID)
	if err != nil {
		return fmt.Errorf("failed to create team assignment: %w", err)
	}
	return nil
}

// AcceptTeamAssignment marks a pending team assignment as accepted.
// Returns an error if the assignment不存在 or is not in pending state.
func (r *EmergencyRepository) AcceptTeamAssignment(ctx context.Context, emergencyID, teamID, userID string) error {
	query := `
		UPDATE emergency_team_assignments
		SET status = 'accepted', accepted_by = $3, accepted_at = NOW()
		WHERE emergency_id = $1 AND team_id = $2 AND status = 'pending'
	`
	result, err := r.db.Exec(ctx, query, emergencyID, teamID, userID)
	if err != nil {
		return fmt.Errorf("failed to accept team assignment: %w", err)
	}
	if result.RowsAffected() == 0 {
		return fmt.Errorf("team assignment not found or not in pending state")
	}
	return nil
}

// RejectTeamAssignment marks a pending team assignment as rejected with the given reason.
func (r *EmergencyRepository) RejectTeamAssignment(ctx context.Context, emergencyID, teamID, userID, reason string) error {
	query := `
		UPDATE emergency_team_assignments
		SET status = 'rejected', rejected_at = NOW(), rejection_reason = $3,
		    accepted_by = NULL, accepted_at = NULL
		WHERE emergency_id = $1 AND team_id = $2 AND status = 'pending'
	`
	result, err := r.db.Exec(ctx, query, emergencyID, teamID, reason)
	if err != nil {
		return fmt.Errorf("failed to reject team assignment: %w", err)
	}
	if result.RowsAffected() == 0 {
		return fmt.Errorf("team assignment not found or not in pending state")
	}
	return nil
}

// --- Create ---

// CreateEmergency inserts a new emergency record. The RequesterID is resolved from
// Firebase UID to the internal user ID. Returns the resolved user ID.
func (r *EmergencyRepository) CreateEmergency(ctx context.Context, emergency *model.Emergency) (string, error) {
	log := util.GetLogger()

	var userID string
	err := r.db.QueryRow(ctx, `SELECT id FROM users WHERE firebase_uid = $1`, emergency.RequesterID).Scan(&userID)
	if err != nil {
		log.Error().Err(err).Str("firebase_uid", emergency.RequesterID).Msg("Failed to resolve user ID")
		return "", fmt.Errorf("user not found: %w", err)
	}

	query := `
		INSERT INTO emergencies (requester_id, type, priority, number_of_people, location, message, status)
		VALUES ($1, $2, $3, $4, ST_SetSRID(ST_MakePoint($5, $6), 4326), $7, $8)
		RETURNING id, created_at, updated_at, expires_at
	`
	err = r.db.QueryRow(ctx, query,
		userID, emergency.EmergencyType, emergency.Priority, emergency.NumberOfPeople,
		emergency.Location.Longitude, emergency.Location.Latitude,
		emergency.Message, emergency.Status,
	).Scan(&emergency.ID, &emergency.CreatedAt, &emergency.UpdatedAt, &emergency.ExpiresAt)
	if err != nil {
		log.Error().Err(err).Msg("Failed to create emergency")
		return "", err
	}

	emergency.RequesterID = userID
	return userID, nil
}

// --- Find ---

// FindByID returns the emergency matching the given ID.
func (r *EmergencyRepository) FindByID(ctx context.Context, id string) (*model.Emergency, error) {
	log := util.GetLogger()

	query := `SELECT ` + emergencySelectCols + ` FROM emergencies e WHERE e.id = $1`
	e, err := scanEmergency(r.db.QueryRow(ctx, query, id))
	if err != nil {
		log.Error().Err(err).Str("id", id).Msg("Failed to find emergency")
		return nil, err
	}
	return e, nil
}

// FindRecentByUser returns the most recent active emergency for the given Firebase UID.
// Returns nil (not an error) if the user has no pending/accepted/assigned/dispatched emergencies.
func (r *EmergencyRepository) FindRecentByUser(ctx context.Context, firebaseUID string, _ int) (*model.Emergency, error) {
	log := util.GetLogger()

	query := `
		SELECT ` + emergencySelectCols + `
		FROM emergencies e
		JOIN users u ON u.firebase_uid = $1
		WHERE e.requester_id = u.id
		AND e.status IN ('pending', 'accepted', 'assigned', 'dispatched')
		ORDER BY e.created_at DESC
		LIMIT 1
	`
	e, err := scanEmergency(r.db.QueryRow(ctx, query, firebaseUID))
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return nil, nil
		}
		log.Error().Err(err).Str("firebase_uid", firebaseUID).Msg("Failed to find recent emergency")
		return nil, err
	}
	return e, nil
}

// FindNearby returns up to 200 active emergencies (pending/accepted/assigned/dispatched)
// ordered newest-first, with authority name and team assignments populated.
func (r *EmergencyRepository) FindNearby(ctx context.Context) ([]model.Emergency, error) {
	log := util.GetLogger()

	query := `
		SELECT ` + emergencyWithNamesSelectCols + `
		FROM emergencies e
		LEFT JOIN authorities a ON a.id = e.authority_id
		WHERE e.status IN ('pending', 'accepted', 'assigned', 'dispatched')
		ORDER BY e.created_at DESC
		LIMIT 200
	`
	rows, err := r.db.Query(ctx, query)
	if err != nil {
		log.Error().Err(err).Msg("Failed to find nearby emergencies")
		return nil, err
	}
	defer rows.Close()

	var emergencies []model.Emergency
	for rows.Next() {
		e, err := scanEmergencyWithNames(rows)
		if err != nil {
			log.Error().Err(err).Msg("Failed to scan emergency row")
			continue
		}
		emergencies = append(emergencies, *e)
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}

	// Bulk load team assignments
	if err := r.LoadTeamAssignments(ctx, emergencies); err != nil {
		log.Error().Err(err).Msg("Failed to load team assignments")
	}

	return emergencies, nil
}

// FindByStatus returns emergencies matching any of the given statuses, with authority name
// and team assignments populated. Limited to 200 results.
func (r *EmergencyRepository) FindByStatus(ctx context.Context, statuses []string) ([]model.Emergency, error) {
	log := util.GetLogger()

	query := `
		SELECT ` + emergencyWithNamesSelectCols + `
		FROM emergencies e
		LEFT JOIN authorities a ON a.id = e.authority_id
		WHERE e.status = ANY($1)
		ORDER BY e.created_at DESC
		LIMIT 200
	`
	rows, err := r.db.Query(ctx, query, statuses)
	if err != nil {
		log.Error().Err(err).Msg("Failed to find emergencies by status")
		return nil, err
	}
	defer rows.Close()

	var emergencies []model.Emergency
	for rows.Next() {
		e, err := scanEmergencyWithNames(rows)
		if err != nil {
			continue
		}
		emergencies = append(emergencies, *e)
	}

	if err := r.LoadTeamAssignments(ctx, emergencies); err != nil {
		log.Error().Err(err).Msg("Failed to load team assignments")
	}

	return emergencies, rows.Err()
}

// FindByTeamID returns emergencies that have at least one assignment for the given team.
// Limited to 100 results with authority name and team assignments populated.
func (r *EmergencyRepository) FindByTeamID(ctx context.Context, teamID string) ([]model.Emergency, error) {
	log := util.GetLogger()

	query := `
		SELECT ` + emergencyWithNamesSelectCols + `
		FROM emergencies e
		LEFT JOIN authorities a ON a.id = e.authority_id
		WHERE EXISTS (
			SELECT 1 FROM emergency_team_assignments eta WHERE eta.emergency_id = e.id AND eta.team_id = $1
		)
		ORDER BY e.created_at DESC
		LIMIT 100
	`
	rows, err := r.db.Query(ctx, query, teamID)
	if err != nil {
		log.Error().Err(err).Str("team_id", teamID).Msg("Failed to find emergencies by team")
		return nil, err
	}
	defer rows.Close()

	var emergencies []model.Emergency
	for rows.Next() {
		e, err := scanEmergencyWithNames(rows)
		if err != nil {
			continue
		}
		emergencies = append(emergencies, *e)
	}

	if err := r.LoadTeamAssignments(ctx, emergencies); err != nil {
		log.Error().Err(err).Msg("Failed to load team assignments")
	}

	return emergencies, rows.Err()
}

// FindByUserTeams returns emergencies assigned to any of the given team IDs.
// Returns an empty slice if no team IDs are provided.
func (r *EmergencyRepository) FindByUserTeams(ctx context.Context, teamIDs []string) ([]model.Emergency, error) {
	log := util.GetLogger()

	if len(teamIDs) == 0 {
		return []model.Emergency{}, nil
	}

	query := `
		SELECT ` + emergencyWithNamesSelectCols + `
		FROM emergencies e
		LEFT JOIN authorities a ON a.id = e.authority_id
		WHERE EXISTS (
			SELECT 1 FROM emergency_team_assignments eta WHERE eta.emergency_id = e.id AND eta.team_id = ANY($1)
		)
		ORDER BY e.created_at DESC
		LIMIT 100
	`
	rows, err := r.db.Query(ctx, query, teamIDs)
	if err != nil {
		log.Error().Err(err).Msg("Failed to find emergencies by user teams")
		return nil, err
	}
	defer rows.Close()

	var emergencies []model.Emergency
	for rows.Next() {
		e, err := scanEmergencyWithNames(rows)
		if err != nil {
			continue
		}
		emergencies = append(emergencies, *e)
	}

	if err := r.LoadTeamAssignments(ctx, emergencies); err != nil {
		log.Error().Err(err).Msg("Failed to load team assignments")
	}

	return emergencies, rows.Err()
}

// --- Status Updates ---

// UpdateStatus sets the emergency status and refreshes updated_at.
func (r *EmergencyRepository) UpdateStatus(ctx context.Context, id string, status model.EmergencyStatus) error {
	log := util.GetLogger()
	_, err := r.db.Exec(ctx,
		`UPDATE emergencies SET status = $1, updated_at = NOW() WHERE id = $2`,
		status, id,
	)
	if err != nil {
		log.Error().Err(err).Str("id", id).Str("status", string(status)).Msg("Failed to update emergency status")
	}
	return err
}

// UpdateEmergencyStatus is a convenience wrapper that delegates to UpdateStatus.
func (r *EmergencyRepository) UpdateEmergencyStatus(ctx context.Context, status model.EmergencyStatus, id string) error {
	return r.UpdateStatus(ctx, id, status)
}

// UpdateEmergencyAlertID links the emergency to the given alert ID.
func (r *EmergencyRepository) UpdateEmergencyAlertID(ctx context.Context, emergencyID, alertID string) error {
	log := util.GetLogger()
	_, err := r.db.Exec(ctx,
		`UPDATE emergencies SET alert_id = $1, updated_at = NOW() WHERE id = $2`,
		alertID, emergencyID,
	)
	if err != nil {
		log.Error().Err(err).Str("emergency_id", emergencyID).Msg("Failed to update alert_id")
	}
	return err
}

// AcceptEmergency transitions a pending emergency to accepted, recording the accepting user.
// teamID is accepted for API compatibility but not stored directly (multi-team model).
func (r *EmergencyRepository) AcceptEmergency(ctx context.Context, emergencyID, userID string, teamID *string) error {
	log := util.GetLogger()
	query := `
		UPDATE emergencies
		SET status = 'accepted', accepted_by_user = $2, accepted_at = NOW(), updated_at = NOW()
		WHERE id = $1 AND status = 'pending'
	`
	result, err := r.db.Exec(ctx, query, emergencyID, userID)
	if err != nil {
		log.Error().Err(err).Str("id", emergencyID).Msg("Failed to accept emergency")
		return err
	}
	if result.RowsAffected() == 0 {
		return fmt.Errorf("emergency not found or already processed")
	}
	return nil
}

// AcceptEmergencyForAuthority transitions a pending emergency to accepted and assigns
// it to the given authority.
func (r *EmergencyRepository) AcceptEmergencyForAuthority(ctx context.Context, emergencyID, userID, authorityID string) error {
	log := util.GetLogger()
	query := `
		UPDATE emergencies
		SET status = 'accepted',
		    accepted_by_user = $2,
		    authority_id = $3,
		    accepted_at = NOW(),
		    updated_at = NOW()
		WHERE id = $1 AND status = 'pending'
	`
	result, err := r.db.Exec(ctx, query, emergencyID, userID, authorityID)
	if err != nil {
		log.Error().Err(err).Str("id", emergencyID).Msg("Failed to accept emergency for authority")
		return err
	}
	if result.RowsAffected() == 0 {
		return fmt.Errorf("emergency not found or already processed")
	}
	return nil
}

// CancelAuthorityAcceptance reverts an accepted emergency back to pending,
// clearing the authority, acceptor, and accepted_at fields.
func (r *EmergencyRepository) CancelAuthorityAcceptance(ctx context.Context, emergencyID string) error {
	log := util.GetLogger()
	query := `
		UPDATE emergencies
		SET status = 'pending',
		    authority_id = NULL,
		    accepted_by_user = NULL,
		    accepted_at = NULL,
		    updated_at = NOW()
		WHERE id = $1 AND status = 'accepted'
	`
	result, err := r.db.Exec(ctx, query, emergencyID)
	if err != nil {
		log.Error().Err(err).Str("id", emergencyID).Msg("Failed to cancel authority acceptance")
		return err
	}
	if result.RowsAffected() == 0 {
		return fmt.Errorf("emergency not found or not in accepted state")
	}
	return nil
}

// AssignEmergency transitions an accepted emergency to assigned on first call.
// For subsequent calls while already assigned or dispatched, the status is unchanged
// but the assigner and timestamp are recorded only once (COALESCE).
func (r *EmergencyRepository) AssignEmergency(ctx context.Context, emergencyID, assignerID string) error {
	log := util.GetLogger()
	// Only transition to assigned if currently accepted; otherwise leave status alone
	query := `
		UPDATE emergencies
		SET status = CASE WHEN status = 'accepted' THEN 'assigned' ELSE status END,
		    assigned_by_user = COALESCE(assigned_by_user, $2),
		    assigned_at = COALESCE(assigned_at, NOW()),
		    updated_at = NOW()
		WHERE id = $1 AND status IN ('accepted', 'assigned', 'dispatched')
	`
	result, err := r.db.Exec(ctx, query, emergencyID, assignerID)
	if err != nil {
		log.Error().Err(err).Str("id", emergencyID).Msg("Failed to assign emergency")
		return err
	}
	if result.RowsAffected() == 0 {
		return fmt.Errorf("emergency not found or not in a valid state for assignment")
	}
	return nil
}

// UpdateEmergencyLifecycle sets the emergency status without enforcing a specific transition rule.
func (r *EmergencyRepository) UpdateEmergencyLifecycle(ctx context.Context, emergencyID string, newStatus model.EmergencyStatus) error {
	log := util.GetLogger()
	_, err := r.db.Exec(ctx,
		`UPDATE emergencies SET status = $1, updated_at = NOW() WHERE id = $2`,
		newStatus, emergencyID,
	)
	if err != nil {
		log.Error().Err(err).Str("id", emergencyID).Str("status", string(newStatus)).Msg("Failed to update lifecycle status")
	}
	return err
}

// DispatchEmergency transitions an assigned emergency to dispatched.
// If the emergency is already dispatched, the operation succeeds silently.
func (r *EmergencyRepository) DispatchEmergency(ctx context.Context, emergencyID string) error {
	log := util.GetLogger()
	query := `
		UPDATE emergencies
		SET status = 'dispatched', dispatched_at = NOW(), updated_at = NOW()
		WHERE id = $1 AND status = 'assigned'
	`
	result, err := r.db.Exec(ctx, query, emergencyID)
	if err != nil {
		log.Error().Err(err).Str("id", emergencyID).Msg("Failed to dispatch emergency")
		return err
	}
	if result.RowsAffected() == 0 {
		// Already dispatched is fine (another team may have already triggered it)
		return nil
	}
	return nil
}

// ResolveEmergency transitions the emergency to resolved with resolution notes.
// No-op if the emergency is already in a terminal state (resolved, expired, or cancelled).
func (r *EmergencyRepository) ResolveEmergency(ctx context.Context, emergencyID, notes string) error {
	log := util.GetLogger()
	query := `
		UPDATE emergencies
		SET status = 'resolved', resolved_at = NOW(), resolution_notes = $2, updated_at = NOW()
		WHERE id = $1 AND status NOT IN ('resolved', 'expired', 'cancelled')
	`
	result, err := r.db.Exec(ctx, query, emergencyID, notes)
	if err != nil {
		log.Error().Err(err).Str("id", emergencyID).Msg("Failed to resolve emergency")
		return err
	}
	if result.RowsAffected() == 0 {
		return fmt.Errorf("emergency not found or already in terminal state")
	}
	return nil
}

// Delete permanently removes an emergency and its associated events (CASCADE).
func (r *EmergencyRepository) Delete(ctx context.Context, id string) error {
	log := util.GetLogger()
	_, err := r.db.Exec(ctx, `DELETE FROM emergencies WHERE id = $1`, id)
	if err != nil {
		log.Error().Err(err).Str("id", id).Msg("Failed to delete emergency")
	}
	return err
}

// --- Expiry ---

// FindExpiredPendingEmergencies returns pending emergencies older than the given
// number of minutes, suitable for automatic expiry processing.
func (r *EmergencyRepository) FindExpiredPendingEmergencies(ctx context.Context, minutes int) ([]*model.Emergency, error) {
	log := util.GetLogger()
	query := `
		SELECT ` + emergencySelectCols + `
		FROM emergencies e
		WHERE e.status = 'pending'
		AND e.created_at < NOW() - INTERVAL '1 minute' * $1
		ORDER BY e.created_at ASC
	`
	rows, err := r.db.Query(ctx, query, minutes)
	if err != nil {
		log.Error().Err(err).Msg("Failed to find expired emergencies")
		return nil, err
	}
	defer rows.Close()

	var emergencies []*model.Emergency
	for rows.Next() {
		e, err := scanEmergency(rows)
		if err != nil {
			continue
		}
		emergencies = append(emergencies, e)
	}
	return emergencies, rows.Err()
}

// --- Audit Events ---

// CreateEvent inserts an audit event for the given emergency, recording the actor,
// event type, old/new status, and optional JSON metadata.
func (r *EmergencyRepository) CreateEvent(ctx context.Context, event *model.EmergencyEvent) error {
	log := util.GetLogger()
	query := `
		INSERT INTO emergency_events (emergency_id, actor_id, event_type, old_status, new_status, metadata)
		VALUES ($1, $2, $3, $4, $5, $6)
		RETURNING id, created_at
	`
	err := r.db.QueryRow(ctx, query,
		event.EmergencyID, event.ActorID, event.EventType,
		event.OldStatus, event.NewStatus, event.Metadata,
	).Scan(&event.ID, &event.CreatedAt)
	if err != nil {
		log.Error().Err(err).Str("emergency_id", event.EmergencyID).Msg("Failed to create emergency event")
		return err
	}
	return nil
}

// FindEventsByEmergencyID returns the full audit trail for the given emergency,
// ordered chronologically.
func (r *EmergencyRepository) FindEventsByEmergencyID(ctx context.Context, emergencyID string) ([]model.EmergencyEvent, error) {
	log := util.GetLogger()
	query := `
		SELECT id, emergency_id, actor_id, event_type, old_status, new_status, metadata, created_at
		FROM emergency_events
		WHERE emergency_id = $1
		ORDER BY created_at ASC
	`
	rows, err := r.db.Query(ctx, query, emergencyID)
	if err != nil {
		log.Error().Err(err).Str("emergency_id", emergencyID).Msg("Failed to find emergency events")
		return nil, err
	}
	defer rows.Close()

	var events []model.EmergencyEvent
	for rows.Next() {
		var ev model.EmergencyEvent
		var metadata []byte
		if err := rows.Scan(
			&ev.ID, &ev.EmergencyID, &ev.ActorID, &ev.EventType,
			&ev.OldStatus, &ev.NewStatus, &metadata, &ev.CreatedAt,
		); err != nil {
			continue
		}
		if len(metadata) > 0 {
			var parsed map[string]any
			if err := json.Unmarshal(metadata, &parsed); err == nil {
				ev.Metadata = parsed
			}
		}
		events = append(events, ev)
	}
	return events, rows.Err()
}

// --- Dashboard ---

// EmergencyStats holds aggregated emergency counts for the admin dashboard.
type EmergencyStats struct {
	Pending    int       `json:"pending"`
	Accepted   int       `json:"accepted"`
	Assigned   int       `json:"assigned"`
	Dispatched int       `json:"dispatched"`
	Resolved   int       `json:"resolved_today"`
	Expired    int       `json:"expired_today"`
	AsOf       time.Time `json:"as_of"`
}

// GetDashboardStats returns live emergency counts broken down by status,
// including today's resolved and expired totals.
func (r *EmergencyRepository) GetDashboardStats(ctx context.Context) (*EmergencyStats, error) {
	log := util.GetLogger()
	query := `
		SELECT
			COUNT(*) FILTER (WHERE status = 'pending') AS pending,
			COUNT(*) FILTER (WHERE status = 'accepted') AS accepted,
			COUNT(*) FILTER (WHERE status = 'assigned') AS assigned,
			COUNT(*) FILTER (WHERE status = 'dispatched') AS dispatched,
			COUNT(*) FILTER (WHERE status = 'resolved' AND resolved_at >= CURRENT_DATE) AS resolved_today,
			COUNT(*) FILTER (WHERE status = 'expired' AND updated_at >= CURRENT_DATE) AS expired_today
		FROM emergencies
	`
	stats := &EmergencyStats{AsOf: time.Now()}
	err := r.db.QueryRow(ctx, query).Scan(
		&stats.Pending, &stats.Accepted, &stats.Assigned,
		&stats.Dispatched, &stats.Resolved, &stats.Expired,
	)
	if err != nil {
		log.Error().Err(err).Msg("Failed to get dashboard stats")
		return nil, err
	}
	return stats, nil
}

// --- Helpers ---

// FindByIDWithNames returns an emergency by ID with the authority name and
// team assignments populated.
func (r *EmergencyRepository) FindByIDWithNames(ctx context.Context, id string) (*model.Emergency, error) {
	log := util.GetLogger()
	query := `
		SELECT ` + emergencyWithNamesSelectCols + `
		FROM emergencies e
		LEFT JOIN authorities a ON a.id = e.authority_id
		WHERE e.id = $1
	`
	e, err := scanEmergencyWithNames(r.db.QueryRow(ctx, query, id))
	if err != nil {
		log.Error().Err(err).Str("id", id).Msg("Failed to find emergency with names")
		return nil, err
	}

	if err := r.LoadTeamAssignmentsForOne(ctx, e); err != nil {
		log.Error().Err(err).Msg("Failed to load team assignments")
	}

	return e, nil
}

// IsTeamAssignedToEmergency reports whether the given team has any assignment record
// for the specified emergency.
func (r *EmergencyRepository) IsTeamAssignedToEmergency(ctx context.Context, emergencyID, teamID string) (bool, error) {
	var exists bool
	err := r.db.QueryRow(ctx,
		`SELECT EXISTS(SELECT 1 FROM emergency_team_assignments WHERE emergency_id = $1 AND team_id = $2)`,
		emergencyID, teamID,
	).Scan(&exists)
	return exists, err
}
