package service

import (
	"context"
	"fmt"

	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/repository"
	"github.com/fms/fms-server/internal/util"
	"github.com/jackc/pgx/v5/pgxpool"
)

type TeamService struct {
	teamRepo      *repository.TeamRepository
	userRepo      *repository.UserRepository
	authorityRepo *repository.AuthorityRepository
	db            *pgxpool.Pool
}

func NewTeamService(teamRepo *repository.TeamRepository, userRepo *repository.UserRepository, authorityRepo *repository.AuthorityRepository, db *pgxpool.Pool) *TeamService {
	return &TeamService{
		teamRepo:      teamRepo,
		userRepo:      userRepo,
		authorityRepo: authorityRepo,
		db:            db,
	}
}

func (s *TeamService) CreateTeam(ctx context.Context, creatorUserID string, team *model.Team) error {
	log := util.GetLogger()

	creator, err := s.userRepo.FindByID(ctx, creatorUserID)
	if err != nil {
		return fmt.Errorf("failed to authenticate creator: %w", err)
	}
	if !creator.HasRole(model.UserRoleResponderAdmin) {
		// Role hierarchy intentionally allows global admins through this gate.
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

func (s *TeamService) GetTeam(ctx context.Context, id string) (*model.Team, error) {
	return s.teamRepo.FindByID(ctx, id)
}

func (s *TeamService) ListTeams(ctx context.Context, activeOnly bool) ([]model.Team, error) {
	return s.teamRepo.FindAll(ctx, activeOnly)
}

func (s *TeamService) UpdateTeam(ctx context.Context, team *model.Team) error {
	return s.teamRepo.Update(ctx, team)
}

func (s *TeamService) DeleteTeam(ctx context.Context, id string) error {
	return s.teamRepo.Delete(ctx, id)
}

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
		// Membership + role promotion must be atomic to avoid partial state where
		// user is in a responder team but still has base user privileges.
		tx, err := s.db.Begin(ctx)
		if err != nil {
			return fmt.Errorf("failed to begin transaction: %w", err)
		}
		defer tx.Rollback(ctx)
		// Safe even after commit; pgx ignores rollback on closed transaction.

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

func (s *TeamService) RemoveMember(ctx context.Context, teamID, userID string) error {
	log := util.GetLogger()

	// Remove the member first
	// Keep membership removal best-effort independent from any later role updates.
	if err := s.teamRepo.RemoveMember(ctx, teamID, userID); err != nil {
		return err
	}

	// Check if user is still a member of any other team
	remainingTeams, err := s.teamRepo.FindTeamsByUser(ctx, userID)
	if err != nil {
		log.Error().Err(err).Str("user_id", userID).Msg("Failed to check remaining teams")
		// Membership removal already succeeded; skip demotion checks on lookup error.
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
			// Only demote plain responder role; never auto-downgrade elevated admins.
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

func (s *TeamService) UpdateMemberRole(ctx context.Context, teamID, userID string, role model.TeamMemberRole) error {
	return s.teamRepo.UpdateMemberRole(ctx, teamID, userID, role)
}

func (s *TeamService) GetMembers(ctx context.Context, teamID string) ([]model.TeamMember, error) {
	return s.teamRepo.FindMembers(ctx, teamID)
}

func (s *TeamService) GetTeamsByUser(ctx context.Context, userID string) ([]model.Team, error) {
	return s.teamRepo.FindTeamsByUser(ctx, userID)
}

// GetAuthorityByAdminUser returns the authority managed by the given admin user
func (s *TeamService) GetAuthorityByAdminUser(ctx context.Context, adminUserID string) (*model.Authority, error) {
	return s.authorityRepo.FindByAdminUser(ctx, adminUserID)
}

func (s *TeamService) GetAuthoritiesByAdminUser(ctx context.Context, adminUserID string) ([]model.Authority, error) {
	return s.authorityRepo.FindAllByAdminUser(ctx, adminUserID)
}

// GetTeamsByAuthority returns all teams belonging to a specific authority
func (s *TeamService) GetTeamsByAuthority(ctx context.Context, authorityID string) ([]model.Team, error) {
	return s.teamRepo.FindByAuthority(ctx, authorityID)
}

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
