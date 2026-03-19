package service

import (
	"context"
	"fmt"

	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/repository"
	"github.com/fms/fms-server/internal/util"
)

// AuthorityService manages emergency-response authorities (e.g., fire
// departments, rescue organisations). Each authority may have an assigned
// admin user (responder_admin role) and one or more response teams.
type AuthorityService struct {
	authorityRepo *repository.AuthorityRepository
	userRepo      *repository.UserRepository
	teamRepo      *repository.TeamRepository
}

// NewAuthorityService creates a new AuthorityService with the given repositories.
func NewAuthorityService(
	authorityRepo *repository.AuthorityRepository,
	userRepo *repository.UserRepository,
	teamRepo *repository.TeamRepository,
) *AuthorityService {
	return &AuthorityService{
		authorityRepo: authorityRepo,
		userRepo:      userRepo,
		teamRepo:      teamRepo,
	}
}

// CreateAuthority creates a new authority. Only admin users may create
// authorities. If an admin user ID is provided, the target user must already
// hold the responder_admin role.
func (s *AuthorityService) CreateAuthority(ctx context.Context, creatorUserID string, authority *model.Authority) error {
	log := util.GetLogger()

	creator, err := s.userRepo.FindByID(ctx, creatorUserID)
	if err != nil {
		return fmt.Errorf("failed to authenticate creator: %w", err)
	}
	if !creator.HasRole(model.UserRoleAdmin) {
		return fmt.Errorf("permission denied: only admin can create authorities")
	}

	if authority.Name == "" {
		return fmt.Errorf("authority name is required")
	}

	// If admin_user_id is provided, verify the user exists and has responder_admin role
	if authority.AdminUserID != nil && *authority.AdminUserID != "" {
		user, err := s.userRepo.FindByID(ctx, *authority.AdminUserID)
		if err != nil {
			return fmt.Errorf("admin user not found: %w", err)
		}
		if !user.HasRole(model.UserRoleResponderAdmin) {
			return fmt.Errorf("assigned admin must have responder_admin role")
		}
	}

	if err := s.authorityRepo.Create(ctx, authority); err != nil {
		log.Error().Err(err).Msg("Failed to create authority")
		return err
	}

	log.Info().Str("authority_id", authority.ID).Str("name", authority.Name).Msg("Authority created")
	return nil
}

// GetAuthority returns an authority by its ID.
func (s *AuthorityService) GetAuthority(ctx context.Context, id string) (*model.Authority, error) {
	return s.authorityRepo.FindByID(ctx, id)
}

// GetAuthorityByAdmin returns the primary authority managed by the given user.
func (s *AuthorityService) GetAuthorityByAdmin(ctx context.Context, adminUserID string) (*model.Authority, error) {
	return s.authorityRepo.FindByAdminUser(ctx, adminUserID)
}

// GetAuthoritiesByAdmin returns all authorities managed by the given user.
func (s *AuthorityService) GetAuthoritiesByAdmin(ctx context.Context, adminUserID string) ([]model.Authority, error) {
	return s.authorityRepo.FindAllByAdminUser(ctx, adminUserID)
}

// ListAuthorities returns all authorities, optionally filtered to active only.
func (s *AuthorityService) ListAuthorities(ctx context.Context, activeOnly bool) ([]model.Authority, error) {
	return s.authorityRepo.FindAll(ctx, activeOnly)
}

// UpdateAuthority persists changes to an authority. If the admin user is being
// reassigned, the new admin must hold the responder_admin role.
func (s *AuthorityService) UpdateAuthority(ctx context.Context, authority *model.Authority) error {
	log := util.GetLogger()

	// If admin_user_id is changing, verify the new admin
	if authority.AdminUserID != nil && *authority.AdminUserID != "" {
		user, err := s.userRepo.FindByID(ctx, *authority.AdminUserID)
		if err != nil {
			return fmt.Errorf("admin user not found: %w", err)
		}
		if !user.HasRole(model.UserRoleResponderAdmin) {
			return fmt.Errorf("assigned admin must have responder_admin role")
		}
	}

	if err := s.authorityRepo.Update(ctx, authority); err != nil {
		log.Error().Err(err).Str("authority_id", authority.ID).Msg("Failed to update authority")
		return err
	}

	log.Info().Str("authority_id", authority.ID).Msg("Authority updated")
	return nil
}

// DeleteAuthority removes an authority by ID.
func (s *AuthorityService) DeleteAuthority(ctx context.Context, id string) error {
	log := util.GetLogger()

	if err := s.authorityRepo.Delete(ctx, id); err != nil {
		log.Error().Err(err).Str("authority_id", id).Msg("Failed to delete authority")
		return err
	}

	log.Info().Str("authority_id", id).Msg("Authority deleted")
	return nil
}

// AssignAdmin assigns a user as the manager of an authority. If the user does
// not already hold the responder_admin role, they are automatically promoted.
func (s *AuthorityService) AssignAdmin(ctx context.Context, authorityID, adminUserID string) error {
	log := util.GetLogger()

	// Verify user exists
	user, err := s.userRepo.FindByID(ctx, adminUserID)
	if err != nil {
		return fmt.Errorf("user not found: %w", err)
	}

	// If user doesn't have responder_admin role, auto-promote them
	if !user.HasRole(model.UserRoleResponderAdmin) {
		log.Info().
			Str("user_id", adminUserID).
			Str("current_role", string(user.Role)).
			Str("new_role", string(model.UserRoleResponderAdmin)).
			Msg("Auto-promoting user to responder_admin for authority management")

		user.Role = model.UserRoleResponderAdmin
		if err := s.userRepo.Update(ctx, user); err != nil {
			return fmt.Errorf("failed to promote user to responder_admin: %w", err)
		}
	}

	authority, err := s.authorityRepo.FindByID(ctx, authorityID)
	if err != nil {
		return fmt.Errorf("authority not found: %w", err)
	}

	authority.AdminUserID = &adminUserID
	if err := s.authorityRepo.Update(ctx, authority); err != nil {
		log.Error().Err(err).Str("authority_id", authorityID).Str("admin_user_id", adminUserID).Msg("Failed to assign admin")
		return err
	}

	log.Info().Str("authority_id", authorityID).Str("admin_user_id", adminUserID).Msg("Admin assigned to authority")
	return nil
}

// RemoveAdmin removes the admin from an authority. If the removed user is not
// an admin of any other authority and holds only the responder_admin role,
// they are automatically demoted to the user role.
func (s *AuthorityService) RemoveAdmin(ctx context.Context, authorityID string) error {
	log := util.GetLogger()

	authority, err := s.authorityRepo.FindByID(ctx, authorityID)
	if err != nil {
		return fmt.Errorf("authority not found: %w", err)
	}

	if authority.AdminUserID == nil {
		return fmt.Errorf("authority has no admin to remove")
	}

	removedAdminID := *authority.AdminUserID

	// Remove admin from authority
	authority.AdminUserID = nil
	if err := s.authorityRepo.Update(ctx, authority); err != nil {
		log.Error().Err(err).Str("authority_id", authorityID).Msg("Failed to remove admin from authority")
		return err
	}

	// Check if this user is admin of any other authority
	otherAuthorities, err := s.authorityRepo.FindAll(ctx, true)
	if err != nil {
		log.Error().Err(err).Str("user_id", removedAdminID).Msg("Failed to check other authorities")
		return nil // Don't fail the removal, just log the error
	}

	isAdminElsewhere := false
	for _, auth := range otherAuthorities {
		if auth.AdminUserID != nil && *auth.AdminUserID == removedAdminID {
			isAdminElsewhere = true
			break
		}
	}

	// Only demote if they're not admin of any other authority and not a admin
	if !isAdminElsewhere {
		user, err := s.userRepo.FindByID(ctx, removedAdminID)
		if err != nil {
			log.Error().Err(err).Str("user_id", removedAdminID).Msg("Failed to find user for demotion")
			return nil // Don't fail the removal
		}

		// Don't demote admins
		if user.Role == model.UserRoleResponderAdmin {
			log.Info().
				Str("user_id", removedAdminID).
				Str("old_role", string(user.Role)).
				Str("new_role", string(model.UserRoleUser)).
				Msg("Auto-demoting user to user role after responder admin removal")

			user.Role = model.UserRoleUser
			if err := s.userRepo.Update(ctx, user); err != nil {
				log.Error().Err(err).Str("user_id", removedAdminID).Msg("Failed to demote user")
				return nil // Don't fail the removal
			}
		}
	}

	log.Info().Str("authority_id", authorityID).Str("removed_admin_id", removedAdminID).Msg("Admin removed from authority")
	return nil
}

// GetTeams returns all teams under an authority
func (s *AuthorityService) GetTeams(ctx context.Context, authorityID string) ([]model.Team, error) {
	return s.teamRepo.FindByAuthority(ctx, authorityID)
}

// IsAdminOfAuthority checks if a user is the admin of a specific authority
func (s *AuthorityService) IsAdminOfAuthority(ctx context.Context, userID, authorityID string) (bool, error) {
	authority, err := s.authorityRepo.FindByID(ctx, authorityID)
	if err != nil {
		return false, err
	}
	if authority == nil {
		return false, nil
	}
	if authority.AdminUserID == nil {
		return false, nil
	}
	return *authority.AdminUserID == userID, nil
}

// CanAdminManageTeam checks if an admin can manage a specific team (team must be under their authority)
func (s *AuthorityService) CanAdminManageTeam(ctx context.Context, adminUserID, teamID string) (bool, error) {
	// Get admin's authority
	authority, err := s.authorityRepo.FindByAdminUser(ctx, adminUserID)
	if err != nil {
		return false, err
	}
	if authority == nil {
		return false, nil
	}

	// Get team and check if it belongs to admin's authority
	team, err := s.teamRepo.FindByID(ctx, teamID)
	if err != nil {
		return false, err
	}
	if team == nil || team.AuthorityID == nil {
		return false, nil
	}

	return *team.AuthorityID == authority.ID, nil
}
