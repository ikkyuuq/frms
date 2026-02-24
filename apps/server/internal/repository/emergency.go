package repository

import (
	"context"
	"encoding/json"
	"fmt"
	"time"

	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/util"
	"github.com/jackc/pgx/v5/pgxpool"
)

type EmergencyRepository struct {
	db *pgxpool.Pool
}

func NewEmergencyRepository(db *pgxpool.Pool) *EmergencyRepository {
	return &EmergencyRepository{db: db}
}

// scanEmergency scans a row into an Emergency struct. Column order must match the SELECT list.
func scanEmergency(scanner interface{ Scan(dest ...any) error }) (*model.Emergency, error) {
	e := &model.Emergency{Location: &model.Location{}}
	err := scanner.Scan(
		&e.ID, &e.RequesterID, &e.AlertID, &e.EmergencyType, &e.Priority,
		&e.NumberOfPeople, &e.Location.Longitude, &e.Location.Latitude,
		&e.Message, &e.Status,
		&e.AuthorityID,
		&e.AcceptedByUser, &e.AssignedToTeam, &e.AcceptedAt,
		&e.AssignedByUser, &e.AssignedAt,
		&e.TeamAcceptedBy, &e.TeamAcceptedAt, &e.TeamRejectedAt, &e.TeamRejectionReason,
		&e.DispatchedAt, &e.ResolvedAt, &e.ResolutionNotes,
		&e.CreatedAt, &e.UpdatedAt, &e.ExpiresAt,
	)
	return e, err
}

const emergencySelectCols = `
	e.id, e.requester_id, e.alert_id, e.type, e.priority,
	e.number_of_people, ST_X(e.location) AS longitude, ST_Y(e.location) AS latitude,
	e.message, e.status,
	e.authority_id,
	e.accepted_by_user, e.assigned_to_team, e.accepted_at,
	e.assigned_by_user, e.assigned_at,
	e.team_accepted_by, e.team_accepted_at, e.team_rejected_at, e.team_rejection_reason,
	e.dispatched_at, e.resolved_at, e.resolution_notes,
	e.created_at, e.updated_at, e.expires_at
`

// --- Create ---

func (r *EmergencyRepository) CreateEmergency(ctx context.Context, emergency *model.Emergency) (string, error) {
	log := util.GetLogger()

	// Resolve firebase_uid → user.id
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

	// Update RequesterID to the resolved UUID so Firebase RTDB sync
	// stores the consistent server UUID (not the Firebase UID).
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

	query := `
		SELECT ` + emergencySelectCols + `
		FROM emergencies e
		JOIN users u ON u.firebase_uid = $1
		WHERE e.requester_id = u.id
		AND e.status IN ('pending', 'accepted', 'assigned', 'on_scene')
		ORDER BY e.created_at DESC
		LIMIT 1
	`
	e, err := scanEmergency(r.db.QueryRow(ctx, query, firebaseUID))
	if err != nil {
		if err.Error() == "no rows in result set" {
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
		LEFT JOIN teams t ON t.id = e.assigned_to_team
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
	return emergencies, rows.Err()
}

func (r *EmergencyRepository) FindByStatus(ctx context.Context, statuses []string) ([]model.Emergency, error) {
	log := util.GetLogger()

	query := `
		SELECT ` + emergencyWithNamesSelectCols + `
		FROM emergencies e
		LEFT JOIN authorities a ON a.id = e.authority_id
		LEFT JOIN teams t ON t.id = e.assigned_to_team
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
			log.Error().Err(err).Msg("Failed to scan emergency row")
			continue
		}
		emergencies = append(emergencies, *e)
	}
	return emergencies, rows.Err()
}

// FindByTeamID returns emergencies assigned to a specific team.
func (r *EmergencyRepository) FindByTeamID(ctx context.Context, teamID string) ([]model.Emergency, error) {
	log := util.GetLogger()

	query := `
		SELECT ` + emergencyWithNamesSelectCols + `
		FROM emergencies e
		LEFT JOIN authorities a ON a.id = e.authority_id
		LEFT JOIN teams t ON t.id = e.assigned_to_team
		WHERE e.assigned_to_team = $1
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
			log.Error().Err(err).Msg("Failed to scan emergency row")
			continue
		}
		emergencies = append(emergencies, *e)
	}
	return emergencies, rows.Err()
}

// FindByUserTeams returns emergencies assigned to any of the user's teams.
func (r *EmergencyRepository) FindByUserTeams(ctx context.Context, teamIDs []string) ([]model.Emergency, error) {
	log := util.GetLogger()

	if len(teamIDs) == 0 {
		log.Debug().Msg("[REPO DEBUG] No team IDs provided")
		return []model.Emergency{}, nil
	}

	log.Debug().Strs("team_ids", teamIDs).Msg("[REPO DEBUG] FindByUserTeams called")

	query := `
		SELECT ` + emergencyWithNamesSelectCols + `
		FROM emergencies e
		LEFT JOIN authorities a ON a.id = e.authority_id
		LEFT JOIN teams t ON t.id = e.assigned_to_team
		WHERE e.assigned_to_team = ANY($1)
		ORDER BY e.created_at DESC
		LIMIT 100
	`
	log.Debug().Str("query", query).Msg("[REPO DEBUG] Executing query")

	rows, err := r.db.Query(ctx, query, teamIDs)
	if err != nil {
		log.Error().Err(err).Msg("[REPO DEBUG] Failed to find emergencies by user teams")
		return nil, err
	}
	defer rows.Close()

	var emergencies []model.Emergency
	for rows.Next() {
		e, err := scanEmergencyWithNames(rows)
		if err != nil {
			log.Error().Err(err).Msg("[REPO DEBUG] Failed to scan emergency row")
			continue
		}
		emergencies = append(emergencies, *e)
	}

	log.Debug().Int("count", len(emergencies)).Msg("[REPO DEBUG] FindByUserTeams completed")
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

// UpdateEmergencyStatus is an alias for backward compatibility.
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

// AcceptEmergency transitions pending → accepted.
func (r *EmergencyRepository) AcceptEmergency(ctx context.Context, emergencyID, userID string, teamID *string) error {
	log := util.GetLogger()

	query := `
		UPDATE emergencies
		SET status = 'accepted', accepted_by_user = $2, assigned_to_team = $3, accepted_at = NOW(), updated_at = NOW()
		WHERE id = $1 AND status = 'pending'
	`
	result, err := r.db.Exec(ctx, query, emergencyID, userID, teamID)
	if err != nil {
		log.Error().Err(err).Str("id", emergencyID).Msg("Failed to accept emergency")
		return err
	}
	if result.RowsAffected() == 0 {
		return fmt.Errorf("emergency not found or already processed")
	}
	return nil
}

// AcceptEmergencyForAuthority transitions pending → accepted and assigns to authority.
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

// CancelAuthorityAcceptance transitions accepted → pending and clears authority assignment.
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

// AssignEmergency transitions accepted → assigned and assigns to a team.
func (r *EmergencyRepository) AssignEmergency(ctx context.Context, emergencyID, teamID, assignerID string) error {
	log := util.GetLogger()

	query := `
		UPDATE emergencies
		SET status = 'assigned',
		    assigned_to_team = $2,
		    assigned_by_user = $3,
		    assigned_at = NOW(),
		    updated_at = NOW()
		WHERE id = $1 AND status = 'accepted'
	`
	result, err := r.db.Exec(ctx, query, emergencyID, teamID, assignerID)
	if err != nil {
		log.Error().Err(err).Str("id", emergencyID).Msg("Failed to assign emergency")
		return err
	}
	if result.RowsAffected() == 0 {
		return fmt.Errorf("emergency not found or not in accepted state")
	}
	return nil
}

// UpdateEmergencyLifecycle updates status for on_scene transition.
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

// AcceptByTeam allows a team member to accept an assigned emergency.
func (r *EmergencyRepository) AcceptByTeam(ctx context.Context, emergencyID, userID string) error {
	log := util.GetLogger()

	query := `
		UPDATE emergencies
		SET status = 'dispatched', dispatched_at = NOW(),
		    team_accepted_by = $2, team_accepted_at = NOW(),
		    team_rejected_at = NULL, team_rejection_reason = NULL,
		    updated_at = NOW()
		WHERE id = $1 AND status = 'assigned' AND assigned_to_team IS NOT NULL
	`
	result, err := r.db.Exec(ctx, query, emergencyID, userID)
	if err != nil {
		log.Error().Err(err).Str("id", emergencyID).Msg("Failed to accept emergency by team")
		return err
	}
	if result.RowsAffected() == 0 {
		return fmt.Errorf("emergency not found, not in assigned state, or not assigned to a team")
	}
	return nil
}

// RejectByTeam allows a team member to reject an assigned emergency.
func (r *EmergencyRepository) RejectByTeam(ctx context.Context, emergencyID, userID, reason string) error {
	log := util.GetLogger()

	query := `
		UPDATE emergencies
		SET team_rejected_at = NOW(), team_rejection_reason = $2,
		    team_accepted_by = NULL, team_accepted_at = NULL,
		    updated_at = NOW()
		WHERE id = $1 AND status = 'assigned' AND assigned_to_team IS NOT NULL
	`
	result, err := r.db.Exec(ctx, query, emergencyID, reason)
	if err != nil {
		log.Error().Err(err).Str("id", emergencyID).Msg("Failed to reject emergency by team")
		return err
	}
	if result.RowsAffected() == 0 {
		return fmt.Errorf("emergency not found, not in assigned state, or not assigned to a team")
	}
	return nil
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
			log.Error().Err(err).Msg("Failed to scan emergency row")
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
			log.Error().Err(err).Msg("Failed to scan event row")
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

type EmergencyStats struct {
	Pending  int       `json:"pending"`
	Accepted int       `json:"accepted"`
	Assigned int       `json:"assigned"`
	OnScene  int       `json:"on_scene"`
	Resolved int       `json:"resolved_today"`
	Expired  int       `json:"expired_today"`
	AsOf     time.Time `json:"as_of"`
}

func (r *EmergencyRepository) GetDashboardStats(ctx context.Context) (*EmergencyStats, error) {
	log := util.GetLogger()

	query := `
		SELECT
			COUNT(*) FILTER (WHERE status = 'pending') AS pending,
			COUNT(*) FILTER (WHERE status = 'accepted') AS accepted,
			COUNT(*) FILTER (WHERE status = 'assigned') AS assigned,
			COUNT(*) FILTER (WHERE status = 'on_scene') AS on_scene,
			COUNT(*) FILTER (WHERE status = 'resolved' AND resolved_at >= CURRENT_DATE) AS resolved_today,
			COUNT(*) FILTER (WHERE status = 'expired' AND updated_at >= CURRENT_DATE) AS expired_today
		FROM emergencies
	`
	stats := &EmergencyStats{AsOf: time.Now()}
	err := r.db.QueryRow(ctx, query).Scan(
		&stats.Pending, &stats.Accepted, &stats.Assigned,
		&stats.OnScene, &stats.Resolved, &stats.Expired,
	)
	if err != nil {
		log.Error().Err(err).Msg("Failed to get dashboard stats")
		return nil, err
	}
	return stats, nil
}

// emergencyWithNamesSelectCols includes emergency data plus authority and team names
const emergencyWithNamesSelectCols = `
	e.id, e.requester_id, e.alert_id, e.type, e.priority,
	e.number_of_people, ST_X(e.location) AS longitude, ST_Y(e.location) AS latitude,
	e.message, e.status,
	e.authority_id,
	a.name AS authority_name,
	e.accepted_by_user, e.assigned_to_team, e.accepted_at,
	t.name AS assigned_to_team_name,
	e.assigned_by_user, e.assigned_at,
	e.team_accepted_by, e.team_accepted_at, e.team_rejected_at, e.team_rejection_reason,
	e.dispatched_at, e.resolved_at, e.resolution_notes,
	e.created_at, e.updated_at, e.expires_at
`

// FindByIDWithNames returns an emergency by ID with authority and team names.
func (r *EmergencyRepository) FindByIDWithNames(ctx context.Context, id string) (*model.Emergency, error) {
	log := util.GetLogger()

	query := `
		SELECT ` + emergencyWithNamesSelectCols + `
		FROM emergencies e
		LEFT JOIN authorities a ON a.id = e.authority_id
		LEFT JOIN teams t ON t.id = e.assigned_to_team
		WHERE e.id = $1
	`
	e, err := scanEmergencyWithNames(r.db.QueryRow(ctx, query, id))
	if err != nil {
		log.Error().Err(err).Str("id", id).Msg("Failed to find emergency with names")
		return nil, err
	}
	return e, nil
}

// scanEmergencyWithNames scans a row into an Emergency including authority and team names.
func scanEmergencyWithNames(scanner interface{ Scan(dest ...any) error }) (*model.Emergency, error) {
	e := &model.Emergency{}
	var authorityID, alertID, message *string
	var locationLongitude, locationLatitude *float64
	var authorityName, teamName *string

	err := scanner.Scan(
		&e.ID, &e.RequesterID, &alertID, &e.EmergencyType, &e.Priority,
		&e.NumberOfPeople, &locationLongitude, &locationLatitude,
		&message, &e.Status,
		&authorityID, &authorityName,
		&e.AcceptedByUser, &e.AssignedToTeam, &e.AcceptedAt,
		&teamName,
		&e.AssignedByUser, &e.AssignedAt,
		&e.TeamAcceptedBy, &e.TeamAcceptedAt, &e.TeamRejectedAt, &e.TeamRejectionReason,
		&e.DispatchedAt, &e.ResolvedAt, &e.ResolutionNotes,
		&e.CreatedAt, &e.UpdatedAt, &e.ExpiresAt,
	)
	if err != nil {
		return nil, err
	}

	if locationLongitude != nil && locationLatitude != nil {
		e.Location = &model.Location{
			Longitude: *locationLongitude,
			Latitude:  *locationLatitude,
		}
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
	if teamName != nil {
		e.AssignedToTeamName = teamName
	}

	return e, nil
}
