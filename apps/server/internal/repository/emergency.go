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

type EmergencyRepository struct {
	db *pgxpool.Pool
}

func NewEmergencyRepository(db *pgxpool.Pool) *EmergencyRepository {
	return &EmergencyRepository{db: db}
}

// --- Column constants (post migration 004: no single-team columns, no on_scene) ---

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

	// Keep nullable DB columns as nil pointers so API responses can distinguish
	// "unset" from empty values produced by zero-value structs.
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

// LoadTeamAssignments loads team assignments for a slice of emergencies.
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
		// Populate by index because emergencies contains value types, not pointers.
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

// CreateTeamAssignment inserts a new team assignment.
func (r *EmergencyRepository) CreateTeamAssignment(ctx context.Context, emergencyID, teamID, assignerID string) error {
	query := `
		INSERT INTO emergency_team_assignments (emergency_id, team_id, assigned_by)
		VALUES ($1, $2, $3)
		-- Idempotent insert so repeated assign clicks/retries do not duplicate rows.
		ON CONFLICT (emergency_id, team_id) DO NOTHING
	`
	_, err := r.db.Exec(ctx, query, emergencyID, teamID, assignerID)
	if err != nil {
		return fmt.Errorf("failed to create team assignment: %w", err)
	}
	return nil
}

// AcceptTeamAssignment marks a team assignment as accepted.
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

// RejectTeamAssignment marks a team assignment as rejected.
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

	// Normalize to internal user ID so downstream code never mixes firebase UID
	// and relational user identifiers.
	emergency.RequesterID = userID
	return userID, nil
}

// --- Find ---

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

func (r *EmergencyRepository) FindRecentByUser(ctx context.Context, firebaseUID string, _ int) (*model.Emergency, error) {
	log := util.GetLogger()
	// The minute window is currently fixed by active-status filtering; keep the
	// arg for API compatibility with older callers.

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

func (r *EmergencyRepository) FindNearby(ctx context.Context) ([]model.Emergency, error) {
	log := util.GetLogger()

	query := `
		SELECT ` + emergencyWithNamesSelectCols + `
		FROM emergencies e
		LEFT JOIN authorities a ON a.id = e.authority_id
		WHERE e.status IN ('pending', 'accepted', 'assigned', 'dispatched')
		ORDER BY e.created_at DESC
		-- Cap payload for map/list consumers; deeper history is accessed per-item.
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

// FindByTeamID returns emergencies with at least one assignment for this team.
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

// FindByUserTeams returns emergencies assigned to any of the user's teams.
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

func (r *EmergencyRepository) UpdateEmergencyStatus(ctx context.Context, status model.EmergencyStatus, id string) error {
	return r.UpdateStatus(ctx, id, status)
}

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

// AcceptEmergency transitions pending -> accepted.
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

// AcceptEmergencyForAuthority transitions pending -> accepted and assigns to authority.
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

// CancelAuthorityAcceptance transitions accepted -> pending.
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

// AssignEmergency transitions accepted -> assigned (first team) or stays assigned/dispatched (additional teams).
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

// UpdateEmergencyLifecycle updates status generically.
func (r *EmergencyRepository) UpdateEmergencyLifecycle(ctx context.Context, emergencyID string, newStatus model.EmergencyStatus) error {
	log := util.GetLogger()
	// Transition validation is enforced at service/model layer; repository keeps
	// this path generic for worker/admin flows.
	_, err := r.db.Exec(ctx,
		`UPDATE emergencies SET status = $1, updated_at = NOW() WHERE id = $2`,
		newStatus, emergencyID,
	)
	if err != nil {
		log.Error().Err(err).Str("id", emergencyID).Str("status", string(newStatus)).Msg("Failed to update lifecycle status")
	}
	return err
}

// DispatchEmergency transitions assigned -> dispatched.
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

// ResolveEmergency transitions to resolved with notes.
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

// Delete permanently removes an emergency and its events (CASCADE).
func (r *EmergencyRepository) Delete(ctx context.Context, id string) error {
	log := util.GetLogger()
	_, err := r.db.Exec(ctx, `DELETE FROM emergencies WHERE id = $1`, id)
	if err != nil {
		log.Error().Err(err).Str("id", id).Msg("Failed to delete emergency")
	}
	return err
}

// --- Expiry ---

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
			// Ignore malformed metadata so timeline rendering still has the core
			// event row (type/status/time) even when JSON payload is corrupted.
			if err := json.Unmarshal(metadata, &parsed); err == nil {
				ev.Metadata = parsed
			}
		}
		events = append(events, ev)
	}
	return events, rows.Err()
}

// --- Dashboard ---

type EmergencyStats struct {
	Pending    int       `json:"pending"`
	Accepted   int       `json:"accepted"`
	Assigned   int       `json:"assigned"`
	Dispatched int       `json:"dispatched"`
	Resolved   int       `json:"resolved_today"`
	Expired    int       `json:"expired_today"`
	AsOf       time.Time `json:"as_of"`
}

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

// FindByIDWithNames returns an emergency by ID with authority name populated.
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

// IsTeamAssignedToEmergency checks if a team has an assignment for the emergency.
func (r *EmergencyRepository) IsTeamAssignedToEmergency(ctx context.Context, emergencyID, teamID string) (bool, error) {
	var exists bool
	err := r.db.QueryRow(ctx,
		`SELECT EXISTS(SELECT 1 FROM emergency_team_assignments WHERE emergency_id = $1 AND team_id = $2)`,
		emergencyID, teamID,
	).Scan(&exists)
	return exists, err
}
