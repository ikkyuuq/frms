package service

import (
	"context"
	"fmt"

	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/repository"
	"github.com/fms/fms-server/internal/util"
	"github.com/jackc/pgx/v5/pgxpool"
)

// TeamService manages response teams within authorities. It handles CRUD
// operations, member management, and automatic role promotion/demotion:
// adding a user-role member to a team promotes them to responder, and removing
// their last team membership demotes them back to user.
type TeamService struct {
	teamRepo      *repository.TeamRepository
	userRepo      *repository.UserRepository
	authorityRepo *repository.AuthorityRepository
	db            *pgxpool.Pool
}

// NewTeamService creates a new TeamService. The pgxpool.Pool is required for
// transactional member+role updates.
func NewTeamService(teamRepo *repository.TeamRepository, userRepo *repository.UserRepository, authorityRepo *repository.AuthorityRepository, db *pgxpool.Pool) *TeamService {
	return &TeamService{
		teamRepo:      teamRepo,
		userRepo:      userRepo,
		authorityRepo: authorityRepo,
		db:            db,
	}
}

// CreateTeam creates a new team under the specified authority. The creator
// must be a responder_admin (or admin) and must be the admin of the target
// authority unless they hold the global admin role.
func (s *TeamService) CreateTeam(ctx context.Context, creatorUserID string, team *model.Team) error {
	log := util.GetLogger()

	creator, err := s.userRepo.FindByID(ctx, creatorUserID)
	if err != nil {
		return fmt.Errorf("failed to authenticate creator: %w", err)
	}
	if !creator.HasRole(model.UserRoleResponderAdmin) {
		return fmt.Errorf("permission denied: only responder_admin or higher can create teams")
	}

	if team.AuthorityID == nil || *team.AuthorityID == "" {
		return fmt.Errorf("authority_id is required")
	}

	authority, err := s.authorityRepo.FindByID(ctx, *team.AuthorityID)
	if err != nil {
		return fmt.Errorf("failed to verify authority: %w", err)
	}

	if !authority.IsActive {
		return fmt.Errorf("authority is inactive")
	}

	if creator.Role != model.UserRoleAdmin {
		if authority.AdminUserID == nil || *authority.AdminUserID != creatorUserID {
			return fmt.Errorf("permission denied: must be admin of the selected authority")
		}
	}

	if team.Name == "" {
		return fmt.Errorf("team name is required")
	}

	if err := s.teamRepo.Create(ctx, team); err != nil {
		log.Error().Err(err).Msg("Failed to create team")
		return err
	}

	log.Info().Str("team_id", team.ID).Str("name", team.Name).Msg("Team created")
	return nil
}

// GetTeam returns a team by ID.
func (s *TeamService) GetTeam(ctx context.Context, id string) (*model.Team, error) {
	return s.teamRepo.FindByID(ctx, id)
}

// ListTeams returns all teams, optionally filtered to active only.
func (s *TeamService) ListTeams(ctx context.Context, activeOnly bool) ([]model.Team, error) {
	return s.teamRepo.FindAll(ctx, activeOnly)
}

// UpdateTeam persists changes to a team record.
func (s *TeamService) UpdateTeam(ctx context.Context, team *model.Team) error {
	return s.teamRepo.Update(ctx, team)
}

// DeleteTeam removes a team by ID.
func (s *TeamService) DeleteTeam(ctx context.Context, id string) error {
	return s.teamRepo.Delete(ctx, id)
}

// AddMember adds a user to a team. If the user currently holds the "user" role,
// the operation runs inside a database transaction that atomically promotes them
// to "responder" and adds the membership record.
func (s *TeamService) AddMember(ctx context.Context, member *model.TeamMember) error {
	log := util.GetLogger()

	// Check if user needs role promotion
	user, err := s.userRepo.FindByID(ctx, member.UserID)
	if err != nil {
		return fmt.Errorf("failed to find user: %w", err)
	}
	if user == nil {
		return fmt.Errorf("user not found")
	}

	// Auto-promote user role if currently 'user' (level 1) -> 'responder' (level 2)
	needsPromotion := user.Role == model.UserRoleUser

	if needsPromotion {
		// Use transaction for atomicity
		tx, err := s.db.Begin(ctx)
		if err != nil {
			return fmt.Errorf("failed to begin transaction: %w", err)
		}
		defer tx.Rollback(ctx)

		// Add member to team
		if err := s.teamRepo.AddMemberTx(ctx, tx, member); err != nil {
			return fmt.Errorf("failed to add team member: %w", err)
		}

		// Promote user role to responder
		if err := s.userRepo.UpdateRoleTx(ctx, tx, member.UserID, model.UserRoleResponder); err != nil {
			return fmt.Errorf("failed to update user role: %w", err)
		}

		// Commit transaction
		if err := tx.Commit(ctx); err != nil {
			return fmt.Errorf("failed to commit transaction: %w", err)
		}

		log.Info().
			Str("user_id", member.UserID).
			Str("team_id", member.TeamID).
			Str("old_role", string(model.UserRoleUser)).
			Str("new_role", string(model.UserRoleResponder)).
			Msg("User auto-promoted to responder when added to team")
	} else {
		// No promotion needed, just add to team
		if err := s.teamRepo.AddMember(ctx, member); err != nil {
			return fmt.Errorf("failed to add team member: %w", err)
		}
	}

	return nil
}

// RemoveMember removes a user from a team. If the user has no remaining team
// memberships and is not an authority admin, they are demoted from "responder"
// back to the "user" role.
func (s *TeamService) RemoveMember(ctx context.Context, teamID, userID string) error {
	log := util.GetLogger()

	// Remove the member first
	if err := s.teamRepo.RemoveMember(ctx, teamID, userID); err != nil {
		return err
	}

	// Check if user is still a member of any other team
	remainingTeams, err := s.teamRepo.FindTeamsByUser(ctx, userID)
	if err != nil {
		log.Error().Err(err).Str("user_id", userID).Msg("Failed to check remaining teams")
		return nil // Don't fail the removal
	}

	// Check if user is admin of any authority
	authority, err := s.authorityRepo.FindByAdminUser(ctx, userID)
	if err != nil {
		log.Error().Err(err).Str("user_id", userID).Msg("Failed to check responder admin status")
		return nil // Don't fail the removal
	}

	// Only demote if:
	// 1. User has no remaining teams
	// 2. User is not admin of any authority
	// 3. User is currently responder (not admin or responder_admin)
	if len(remainingTeams) == 0 && authority == nil {
		user, err := s.userRepo.FindByID(ctx, userID)
		if err != nil {
			log.Error().Err(err).Str("user_id", userID).Msg("Failed to find user for demotion")
			return nil // Don't fail the removal
		}

		if user.Role == model.UserRoleResponder {
			log.Info().
				Str("user_id", userID).
				Str("old_role", string(user.Role)).
				Str("new_role", string(model.UserRoleUser)).
				Msg("Auto-demoting user to user role after team removal")

			user.Role = model.UserRoleUser
			if err := s.userRepo.Update(ctx, user); err != nil {
				log.Error().Err(err).Str("user_id", userID).Msg("Failed to demote user")
				return nil // Don't fail the removal
			}
		}
	}

	return nil
}

// UpdateMemberRole changes a member's role within a team (e.g., member to lead).
func (s *TeamService) UpdateMemberRole(ctx context.Context, teamID, userID string, role model.TeamMemberRole) error {
	return s.teamRepo.UpdateMemberRole(ctx, teamID, userID, role)
}

// GetMembers returns all members of a team.
func (s *TeamService) GetMembers(ctx context.Context, teamID string) ([]model.TeamMember, error) {
	return s.teamRepo.FindMembers(ctx, teamID)
}

// GetTeamsByUser returns all teams a user belongs to.
func (s *TeamService) GetTeamsByUser(ctx context.Context, userID string) ([]model.Team, error) {
	return s.teamRepo.FindTeamsByUser(ctx, userID)
}

// GetAuthorityByAdminUser returns the primary authority managed by the given admin user.
func (s *TeamService) GetAuthorityByAdminUser(ctx context.Context, adminUserID string) (*model.Authority, error) {
	return s.authorityRepo.FindByAdminUser(ctx, adminUserID)
}

// GetAuthoritiesByAdminUser returns all authorities managed by the given admin user.
func (s *TeamService) GetAuthoritiesByAdminUser(ctx context.Context, adminUserID string) ([]model.Authority, error) {
	return s.authorityRepo.FindAllByAdminUser(ctx, adminUserID)
}

// GetTeamsByAuthority returns all teams belonging to the specified authority.
func (s *TeamService) GetTeamsByAuthority(ctx context.Context, authorityID string) ([]model.Team, error) {
	return s.teamRepo.FindByAuthority(ctx, authorityID)
}

// GetTeamsByAdminUser returns all teams under authorities managed by the given admin.
func (s *TeamService) GetTeamsByAdminUser(ctx context.Context, adminUserID string) ([]model.Team, error) {
	return s.teamRepo.FindByAdminUser(ctx, adminUserID)
}

// FindTeamsInRange returns teams whose command center covers the given point.
func (s *TeamService) FindTeamsInRange(ctx context.Context, lat, lon float64) ([]model.Team, error) {
	return s.teamRepo.FindTeamsInRange(ctx, lat, lon)
}

// FindAdminsByTeam returns admin/lead members of a team for notification routing.
func (s *TeamService) FindAdminsByTeam(ctx context.Context, teamID string) ([]*model.User, error) {
	return s.teamRepo.FindAdminsByTeam(ctx, teamID)
}
