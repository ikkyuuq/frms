package repository

import (
	"context"
	"errors"

	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/util"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

// TeamRepository manages response teams and their members in PostgreSQL.
// Teams belong to authorities and are used for emergency dispatch and notification routing.
type TeamRepository struct {
	db *pgxpool.Pool
}

// NewTeamRepository returns a TeamRepository backed by the given connection pool.
func NewTeamRepository(db *pgxpool.Pool) *TeamRepository {
	return &TeamRepository{db: db}
}

// teamSelectCols is the canonical column list for team queries.
const teamSelectCols = `
	t.id, t.authority_id, t.name, t.description,
	t.contact_email, t.contact_phone, t.is_active, t.created_at, t.updated_at
`

// scanTeamWithCount scans a team row including the computed member_count column.
func scanTeamWithCount(scanner interface{ Scan(dest ...any) error }) (*model.Team, error) {
	t := &model.Team{}
	var authorityID, description, contactEmail, contactPhone *string
	err := scanner.Scan(
		&t.ID, &authorityID, &t.Name, &description,
		&contactEmail, &contactPhone, &t.IsActive, &t.CreatedAt, &t.UpdatedAt,
		&t.MemberCount,
	)
	if err != nil {
		return nil, err
	}
	if authorityID != nil {
		t.AuthorityID = authorityID
	}
	if description != nil {
		t.Description = *description
	}
	if contactEmail != nil {
		t.ContactEmail = *contactEmail
	}
	if contactPhone != nil {
		t.ContactPhone = *contactPhone
	}
	return t, nil
}

// scanTeam scans a base team row without member count.
func scanTeam(scanner interface{ Scan(dest ...any) error }) (*model.Team, error) {
	t := &model.Team{}
	var authorityID, description, contactEmail, contactPhone *string
	err := scanner.Scan(
		&t.ID, &authorityID, &t.Name, &description,
		&contactEmail, &contactPhone, &t.IsActive, &t.CreatedAt, &t.UpdatedAt,
	)
	if err != nil {
		return nil, err
	}
	if authorityID != nil {
		t.AuthorityID = authorityID
	}
	if description != nil {
		t.Description = *description
	}
	if contactEmail != nil {
		t.ContactEmail = *contactEmail
	}
	if contactPhone != nil {
		t.ContactPhone = *contactPhone
	}
	return t, nil
}

// scanTeamWithRole scans a team row including member_count and the current user's role on the team.
func scanTeamWithRole(scanner interface{ Scan(dest ...any) error }) (*model.Team, error) {
	t := &model.Team{}
	var authorityID, description, contactEmail, contactPhone *string
	var role string
	err := scanner.Scan(
		&t.ID, &authorityID, &t.Name, &description,
		&contactEmail, &contactPhone, &t.IsActive, &t.CreatedAt, &t.UpdatedAt,
		&t.MemberCount, &role,
	)
	if err != nil {
		return nil, err
	}
	if authorityID != nil {
		t.AuthorityID = authorityID
	}
	if description != nil {
		t.Description = *description
	}
	if contactEmail != nil {
		t.ContactEmail = *contactEmail
	}
	if contactPhone != nil {
		t.ContactPhone = *contactPhone
	}
	if role != "" {
		memberRole := model.TeamMemberRole(role)
		t.MyRole = &memberRole
	}
	return t, nil
}

// Create inserts a new team and populates the returned ID, CreatedAt, and UpdatedAt.
func (r *TeamRepository) Create(ctx context.Context, team *model.Team) error {
	log := util.GetLogger()

	query := `
		INSERT INTO teams (authority_id, name, description, contact_email, contact_phone, is_active)
		VALUES ($1, $2, $3, $4, $5, $6)
		RETURNING id, created_at, updated_at
	`
	err := r.db.QueryRow(ctx, query,
		team.AuthorityID, team.Name, team.Description,
		team.ContactEmail, team.ContactPhone, team.IsActive,
	).Scan(&team.ID, &team.CreatedAt, &team.UpdatedAt)
	if err != nil {
		log.Error().Err(err).Str("name", team.Name).Msg("Failed to create team")
		return err
	}
	return nil
}

// FindByID returns the team matching the given ID, including its active member count.
func (r *TeamRepository) FindByID(ctx context.Context, id string) (*model.Team, error) {
	log := util.GetLogger()

	query := `
		SELECT ` + teamSelectCols + `,
		       (SELECT COUNT(*) FROM team_members tm WHERE tm.team_id = t.id AND tm.is_active = TRUE) AS member_count
		FROM teams t
		WHERE t.id = $1
	`
	t, err := scanTeamWithCount(r.db.QueryRow(ctx, query, id))
	if err != nil {
		log.Warn().Err(err).Str("id", id).Msg("Failed to find team")
		return nil, err
	}
	return t, nil
}

// FindAll returns all teams ordered by name. When activeOnly is true, only active teams are returned.
func (r *TeamRepository) FindAll(ctx context.Context, activeOnly bool) ([]model.Team, error) {
	log := util.GetLogger()

	query := `
		SELECT ` + teamSelectCols + `,
		       (SELECT COUNT(*) FROM team_members tm WHERE tm.team_id = t.id AND tm.is_active = TRUE) AS member_count
		FROM teams t
	`
	if activeOnly {
		query += ` WHERE t.is_active = TRUE`
	}
	query += ` ORDER BY t.name ASC`

	rows, err := r.db.Query(ctx, query)
	if err != nil {
		log.Error().Err(err).Msg("Failed to list teams")
		return nil, err
	}
	defer rows.Close()

	var teams []model.Team
	for rows.Next() {
		t, err := scanTeamWithCount(rows)
		if err != nil {
			log.Error().Err(err).Msg("Failed to scan team row")
			continue
		}
		teams = append(teams, *t)
	}
	return teams, rows.Err()
}

// Update modifies an existing team's fields and refreshes updated_at.
func (r *TeamRepository) Update(ctx context.Context, team *model.Team) error {
	log := util.GetLogger()

	query := `
		UPDATE teams
		SET authority_id = $2, name = $3, description = $4,
		    contact_email = $5, contact_phone = $6, is_active = $7, updated_at = NOW()
		WHERE id = $1
		RETURNING updated_at
	`
	err := r.db.QueryRow(ctx, query,
		team.ID, team.AuthorityID, team.Name, team.Description,
		team.ContactEmail, team.ContactPhone, team.IsActive,
	).Scan(&team.UpdatedAt)
	if err != nil {
		log.Error().Err(err).Str("id", team.ID).Msg("Failed to update team")
		return err
	}
	return nil
}

// Delete soft-deactivates the team by setting is_active to FALSE.
func (r *TeamRepository) Delete(ctx context.Context, id string) error {
	log := util.GetLogger()

	_, err := r.db.Exec(ctx, `UPDATE teams SET is_active = FALSE, updated_at = NOW() WHERE id = $1`, id)
	if err != nil {
		log.Error().Err(err).Str("id", id).Msg("Failed to delete team")
	}
	return err
}

// FindTeamsInRange returns active teams whose parent authority's coverage area
// (center + response_radius_km) contains the given coordinates. Uses PostGIS ST_DistanceSphere.
func (r *TeamRepository) FindTeamsInRange(ctx context.Context, lat, lon float64) ([]model.Team, error) {
	log := util.GetLogger()

	query := `
		SELECT ` + teamSelectCols + `,
		       (SELECT COUNT(*) FROM team_members tm WHERE tm.team_id = t.id AND tm.is_active = TRUE) AS member_count
		FROM teams t
		JOIN authorities a ON a.id = t.authority_id
		WHERE t.is_active = TRUE
		  AND a.is_active = TRUE
		  AND a.center_latitude IS NOT NULL
		  AND a.center_longitude IS NOT NULL
		  AND ST_DistanceSphere(
		        ST_SetSRID(ST_MakePoint(a.center_longitude, a.center_latitude), 4326),
		        ST_SetSRID(ST_MakePoint($2, $1), 4326)
		      ) <= (a.response_radius_km * 1000)
		ORDER BY t.name ASC
	`

	rows, err := r.db.Query(ctx, query, lat, lon)
	if err != nil {
		log.Error().Err(err).Float64("lat", lat).Float64("lon", lon).Msg("Failed to find teams in range")
		return nil, err
	}
	defer rows.Close()

	var teams []model.Team
	for rows.Next() {
		t, err := scanTeamWithCount(rows)
		if err != nil {
			log.Error().Err(err).Msg("Failed to scan team row")
			continue
		}
		teams = append(teams, *t)
	}
	return teams, rows.Err()
}

// --- Team Members ---

// AddMember adds or reactivates a user in the team with the given role.
// If the user is already a member, their role is updated.
func (r *TeamRepository) AddMember(ctx context.Context, member *model.TeamMember) error {
	log := util.GetLogger()

	query := `
		INSERT INTO team_members (team_id, user_id, role, is_active)
		VALUES ($1, $2, $3, TRUE)
		ON CONFLICT (team_id, user_id) DO UPDATE SET role = $3, is_active = TRUE
		RETURNING id, joined_at
	`
	err := r.db.QueryRow(ctx, query,
		member.TeamID, member.UserID, member.Role,
	).Scan(&member.ID, &member.JoinedAt)
	if err != nil {
		log.Error().Err(err).Str("team_id", member.TeamID).Str("user_id", member.UserID).Msg("Failed to add team member")
	}
	return err
}

// AddMemberTx adds or reactivates a team member within the given transaction.
func (r *TeamRepository) AddMemberTx(ctx context.Context, tx pgx.Tx, member *model.TeamMember) error {
	log := util.GetLogger()

	query := `
		INSERT INTO team_members (team_id, user_id, role, is_active)
		VALUES ($1, $2, $3, TRUE)
		ON CONFLICT (team_id, user_id) DO UPDATE SET role = $3, is_active = TRUE
		RETURNING id, joined_at
	`
	err := tx.QueryRow(ctx, query, member.TeamID, member.UserID, member.Role).Scan(&member.ID, &member.JoinedAt)
	if err != nil {
		log.Error().Err(err).Str("team_id", member.TeamID).Str("user_id", member.UserID).Msg("Failed to add team member (tx)")
	}
	return err
}

// RemoveMember soft-removes a user from the team by setting is_active to FALSE.
func (r *TeamRepository) RemoveMember(ctx context.Context, teamID, userID string) error {
	log := util.GetLogger()

	_, err := r.db.Exec(ctx,
		`UPDATE team_members SET is_active = FALSE WHERE team_id = $1 AND user_id = $2`,
		teamID, userID,
	)
	if err != nil {
		log.Error().Err(err).Str("team_id", teamID).Str("user_id", userID).Msg("Failed to remove team member")
	}
	return err
}

// UpdateMemberRole changes the role of an active team member.
func (r *TeamRepository) UpdateMemberRole(ctx context.Context, teamID, userID string, role model.TeamMemberRole) error {
	log := util.GetLogger()

	_, err := r.db.Exec(ctx,
		`UPDATE team_members SET role = $3 WHERE team_id = $1 AND user_id = $2 AND is_active = TRUE`,
		teamID, userID, role,
	)
	if err != nil {
		log.Error().Err(err).Str("team_id", teamID).Str("user_id", userID).Msg("Failed to update member role")
	}
	return err
}

// FindMembers returns all active members of the given team, ordered by role descending then join date.
func (r *TeamRepository) FindMembers(ctx context.Context, teamID string) ([]model.TeamMember, error) {
	log := util.GetLogger()

	query := `
		SELECT tm.id, tm.team_id, tm.user_id, tm.role, tm.is_active, tm.joined_at,
		       u.display_name, u.email, u.role
		FROM team_members tm
		JOIN users u ON u.id = tm.user_id
		WHERE tm.team_id = $1 AND tm.is_active = TRUE
		ORDER BY tm.role DESC, tm.joined_at ASC
	`

	rows, err := r.db.Query(ctx, query, teamID)
	if err != nil {
		log.Error().Err(err).Str("team_id", teamID).Msg("Failed to find team members")
		return nil, err
	}
	defer rows.Close()

	var members []model.TeamMember
	for rows.Next() {
		var m model.TeamMember
		m.User = &model.User{}
		if err := rows.Scan(
			&m.ID, &m.TeamID, &m.UserID, &m.Role, &m.IsActive, &m.JoinedAt,
			&m.User.DisplayName, &m.User.Email, &m.User.Role,
		); err != nil {
			log.Error().Err(err).Msg("Failed to scan team member row")
			continue
		}
		m.User.ID = m.UserID
		members = append(members, m)
	}
	return members, rows.Err()
}

// FindTeamsByUser returns all active teams the user belongs to, with the user's role populated.
func (r *TeamRepository) FindTeamsByUser(ctx context.Context, userID string) ([]model.Team, error) {
	log := util.GetLogger()

	log.Debug().Str("user_id", userID).Msg("[REPO DEBUG] FindTeamsByUser called")

	query := `
		SELECT ` + teamSelectCols + `, 
			(SELECT COUNT(*) FROM team_members WHERE team_id = t.id AND is_active = TRUE) as member_count,
			tm.role
		FROM teams t
		JOIN team_members tm ON tm.team_id = t.id
		WHERE tm.user_id = $1 AND tm.is_active = TRUE AND t.is_active = TRUE
	`
	log.Debug().Str("query", query).Msg("[REPO DEBUG] Executing team query")

	rows, err := r.db.Query(ctx, query, userID)
	if err != nil {
		log.Error().Err(err).Str("user_id", userID).Msg("[REPO DEBUG] Failed to find teams by user")
		return nil, err
	}
	defer rows.Close()

	var teams []model.Team
	for rows.Next() {
		t, err := scanTeamWithRole(rows)
		if err != nil {
			log.Error().Err(err).Msg("[REPO DEBUG] Failed to scan team row with role")
			continue
		}
		teams = append(teams, *t)
		log.Debug().
			Str("team_id", t.ID).
			Str("team_name", t.Name).
			Str("role", func() string {
				if t.MyRole != nil {
					return string(*t.MyRole)
				}
				return "null"
			}()).
			Msg("[REPO DEBUG] Scanned team")
	}

	log.Debug().Int("count", len(teams)).Msg("[REPO DEBUG] FindTeamsByUser completed")
	return teams, rows.Err()
}

// FindAdminsByTeam returns active users with the "lead" role on the given team.
// Used for emergency notification routing to team leadership.
func (r *TeamRepository) FindAdminsByTeam(ctx context.Context, teamID string) ([]*model.User, error) {
	log := util.GetLogger()

	query := `
		SELECT u.id, u.email, u.display_name, u.role,
		       u.push_enabled, u.email_enabled
		FROM users u
		JOIN team_members tm ON tm.user_id = u.id
		WHERE tm.team_id = $1
		  AND tm.is_active = TRUE
		  AND tm.role = 'lead'
		  AND u.is_active = TRUE
	`
	rows, err := r.db.Query(ctx, query, teamID)
	if err != nil {
		log.Error().Err(err).Str("team_id", teamID).Msg("Failed to find team leads")
		return nil, err
	}
	defer rows.Close()

	var users []*model.User
	for rows.Next() {
		u := &model.User{}
		if err := rows.Scan(
			&u.ID, &u.Email, &u.DisplayName, &u.Role,
			&u.PushEnabled, &u.EmailEnabled,
		); err != nil {
			log.Error().Err(err).Msg("Failed to scan user row")
			continue
		}
		users = append(users, u)
	}
	return users, rows.Err()
}

// FindByAuthority returns all active teams under the given authority.
func (r *TeamRepository) FindByAuthority(ctx context.Context, authorityID string) ([]model.Team, error) {
	log := util.GetLogger()

	query := `
		SELECT ` + teamSelectCols + `,
		       (SELECT COUNT(*) FROM team_members tm WHERE tm.team_id = t.id AND tm.is_active = TRUE) AS member_count
		FROM teams t
		WHERE t.authority_id = $1 AND t.is_active = TRUE
		ORDER BY t.name ASC
	`
	rows, err := r.db.Query(ctx, query, authorityID)
	if err != nil {
		log.Error().Err(err).Str("authority_id", authorityID).Msg("Failed to find teams by authority")
		return nil, err
	}
	defer rows.Close()

	var teams []model.Team
	for rows.Next() {
		t, err := scanTeamWithCount(rows)
		if err != nil {
			log.Error().Err(err).Msg("Failed to scan team row")
			continue
		}
		teams = append(teams, *t)
	}
	return teams, rows.Err()
}

// FindByAdminUser returns all active teams under authorities managed by the given admin user.
func (r *TeamRepository) FindByAdminUser(ctx context.Context, adminUserID string) ([]model.Team, error) {
	log := util.GetLogger()

	query := `
		SELECT ` + teamSelectCols + `,
		       (SELECT COUNT(*) FROM team_members tm WHERE tm.team_id = t.id AND tm.is_active = TRUE) AS member_count
		FROM teams t
		JOIN authorities a ON a.id = t.authority_id
		WHERE a.admin_user_id = $1
		  AND a.is_active = TRUE
		  AND t.is_active = TRUE
		ORDER BY t.name ASC
	`

	rows, err := r.db.Query(ctx, query, adminUserID)
	if err != nil {
		log.Error().Err(err).Str("admin_user_id", adminUserID).Msg("Failed to find teams by admin user")
		return nil, err
	}
	defer rows.Close()

	teams := make([]model.Team, 0)
	for rows.Next() {
		t, err := scanTeamWithCount(rows)
		if err != nil {
			log.Error().Err(err).Str("admin_user_id", adminUserID).Msg("Failed to scan team row")
			continue
		}
		teams = append(teams, *t)
	}

	if err := rows.Err(); err != nil {
		return nil, err
	}

	return teams, nil
}

// IsUserTeamLead reports whether the user has the "lead" or "admin" role on the given team.
func (r *TeamRepository) IsUserTeamLead(ctx context.Context, teamID, userID string) (bool, error) {
	log := util.GetLogger()

	query := `
		SELECT EXISTS(
			SELECT 1 FROM team_members
			WHERE team_id = $1 AND user_id = $2 AND role IN ('lead', 'admin') AND is_active = TRUE
		)
	`
	var isLead bool
	err := r.db.QueryRow(ctx, query, teamID, userID).Scan(&isLead)
	if err != nil {
		log.Error().Err(err).Str("team_id", teamID).Str("user_id", userID).Msg("Failed to check team lead status")
		return false, err
	}
	return isLead, nil
}

// GetTeamMemberRole returns the user's role on the given team.
// Returns an empty string without error if the user is not a member.
func (r *TeamRepository) GetTeamMemberRole(ctx context.Context, teamID, userID string) (model.TeamMemberRole, error) {
	log := util.GetLogger()

	query := `
		SELECT role FROM team_members
		WHERE team_id = $1 AND user_id = $2 AND is_active = TRUE
	`
	var role string
	err := r.db.QueryRow(ctx, query, teamID, userID).Scan(&role)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return "", nil // Not a member
		}
		log.Error().Err(err).Str("team_id", teamID).Str("user_id", userID).Msg("Failed to get team member role")
		return "", err
	}
	return model.TeamMemberRole(role), nil
}
