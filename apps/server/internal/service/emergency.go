package service

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/fms/fms-server/internal/client"
	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/repository"
	"github.com/fms/fms-server/internal/util"
)

type EmergencyService struct {
	dbClient            *client.DatabaseClient
	emergencyRepo       *repository.EmergencyRepository
	teamRepo            *repository.TeamRepository
	authorityRepo       *repository.AuthorityRepository
	alertService        *AlertService
	notificationService *NotificationService
}

func NewEmergencyService(
	dbClient *client.DatabaseClient,
	emergencyRepo *repository.EmergencyRepository,
	teamRepo *repository.TeamRepository,
	authorityRepo *repository.AuthorityRepository,
	alertService *AlertService,
	notificationService *NotificationService,
) *EmergencyService {
	return &EmergencyService{
		dbClient:            dbClient,
		emergencyRepo:       emergencyRepo,
		teamRepo:            teamRepo,
		authorityRepo:       authorityRepo,
		alertService:        alertService,
		notificationService: notificationService,
	}
}

const EmergencyExpiryMinutes = 30

func (s *EmergencyService) CreateEmergency(ctx context.Context, emergency *model.Emergency) (string, error) {
	log := util.GetLogger()

	source, err := s.emergencyRepo.CreateEmergency(ctx, emergency)
	if err != nil {
		log.Error().Err(err).Msg("Failed to create emergency")
		return "", err
	}

	// Log creation event
	s.logEvent(ctx, emergency.ID, &source, "created", nil, strPtr(string(emergency.Status)), nil)

	// Sync to Firebase RTDB
	s.syncToFirebase(ctx, emergency, "set")

	return source, nil
}

// TriggerEmergency creates an emergency, creates an alert, and dispatches notifications.
func (s *EmergencyService) TriggerEmergency(ctx context.Context, firebaseUID, requesterUserID, message string, emergencyType model.EmergencyType, numberOfPeople int, location model.Location) error {
	log := util.GetLogger()

	// Spam protection
	recent, err := s.emergencyRepo.FindRecentByUser(ctx, firebaseUID, int(EmergencyExpiryMinutes))
	if err != nil {
		log.Error().Err(err).Str("firebase_uid", firebaseUID).Msg("Failed to check recent emergency")
	}
	if recent != nil {
		return fmt.Errorf("emergency already active - please wait for response")
	}

	emergency := &model.Emergency{
		RequesterID:    firebaseUID,
		Status:         model.EmergencyStatusPending,
		EmergencyType:  emergencyType,
		Priority:       model.EmergencyPriorityHigh,
		NumberOfPeople: numberOfPeople,
		Message:        message,
		Location:       &location,
	}

	source, err := s.CreateEmergency(ctx, emergency)
	if err != nil {
		return fmt.Errorf("failed to create emergency: %w", err)
	}

	log.Info().Str("firebase_uid", firebaseUID).Str("emergency_id", emergency.ID).Msg("Emergency created, triggering alert")

	// Build emergency alert
	alert := NewAlertBuilder().
		WithEvent(model.AlertEventEmergency).
		WithSeverity(model.AlertSeverityCritical).
		WithSource(source).
		WithSourceType(model.AlertSourceTypeUser).
		WithMessage("Emergency Requested: "+emergencyType.String()).
		WithLocation(location.Latitude, location.Longitude).
		WithMetadata("emergency_id", emergency.ID).
		WithMetadata("emergency_type", emergencyType).
		WithMetadata("number_of_people", numberOfPeople).
		WithExcludedIDs([]string{requesterUserID}).
		Build()

	id, err := s.alertService.CreateAlert(ctx, alert)
	if err != nil {
		log.Error().Err(err).Str("emergency_id", emergency.ID).Msg("Failed to create emergency alert")
		return fmt.Errorf("emergency created but alert failed: %w", err)
	}

	alert.ID = *id

	// Link alert to emergency
	if err := s.emergencyRepo.UpdateEmergencyAlertID(ctx, emergency.ID, alert.ID); err != nil {
		log.Warn().Err(err).Str("emergency_id", emergency.ID).Msg("Failed to link alert to emergency (non-fatal)")
	}

	log.Info().Str("alert_id", alert.ID).Str("emergency_id", emergency.ID).Msg("Emergency alert dispatched")
	return nil
}

func (s *EmergencyService) CancelEmergency(ctx context.Context, firebaseUID string) error {
	log := util.GetLogger()

	emergency, err := s.emergencyRepo.FindRecentByUser(ctx, firebaseUID, int(EmergencyExpiryMinutes))
	if err != nil {
		return err
	}
	if emergency == nil {
		return errors.New("emergency not found")
	}
	if emergency.Status != model.EmergencyStatusPending {
		return errors.New("only pending emergencies can be cancelled")
	}

	// Permanently delete the emergency (deep removal)
	if err := s.emergencyRepo.Delete(ctx, emergency.ID); err != nil {
		log.Error().Err(err).Str("emergency_id", emergency.ID).Msg("Failed to delete emergency")
		return err
	}

	// Remove from Firebase
	if s.dbClient != nil {
		path := fmt.Sprintf("emergencies/%s", emergency.ID)
		if err := s.dbClient.Remove(ctx, path); err != nil {
			log.Error().Err(err).Str("id", emergency.ID).Msg("Failed to remove from Firebase RTDB")
		}
	}

	log.Info().Str("emergency_id", emergency.ID).Msg("Emergency permanently deleted by user cancellation")
	return nil
}

// Authority admin accepts an emergency. Sets accepted_by_user and optionally accepted_by_team.
func (s *EmergencyService) AcceptEmergency(ctx context.Context, emergencyID, userID string, teamID *string) error {
	log := util.GetLogger()

	// Verify emergency exists and is pending
	emergency, err := s.emergencyRepo.FindByID(ctx, emergencyID)
	if err != nil {
		return fmt.Errorf("emergency not found: %w", err)
	}
	if emergency.Status != model.EmergencyStatusPending {
		return fmt.Errorf("emergency is not pending (current: %s)", emergency.Status)
	}
	if emergency.RequesterID == userID {
		return fmt.Errorf("cannot accept your own emergency")
	}

	oldStatus := string(emergency.Status)
	if err := s.emergencyRepo.AcceptEmergency(ctx, emergencyID, userID, teamID); err != nil {
		log.Error().Err(err).Str("id", emergencyID).Msg("Failed to accept emergency")
		return err
	}

	s.logEvent(ctx, emergencyID, &userID, "accepted", &oldStatus, strPtr("accepted"), map[string]any{"team_id": teamID})

	// Sync updated status
	updated, _ := s.emergencyRepo.FindByIDWithNames(ctx, emergencyID)
	if updated != nil {
		s.syncToFirebase(ctx, updated, "set")
	}

	log.Info().Str("emergency_id", emergencyID).Str("accepted_by", userID).Msg("Emergency accepted")
	return nil
}

// AcceptEmergencyForAuthority accepts an emergency on behalf of an authority (admin only).
// This assigns the authority to the emergency without assigning a specific team yet.
func (s *EmergencyService) AcceptEmergencyForAuthority(ctx context.Context, emergencyID, userID, authorityID string) error {
	log := util.GetLogger()

	// Verify emergency exists and is pending
	emergency, err := s.emergencyRepo.FindByID(ctx, emergencyID)
	if err != nil {
		return fmt.Errorf("emergency not found: %w", err)
	}
	if emergency.Status != model.EmergencyStatusPending {
		return fmt.Errorf("emergency is not pending (current: %s)", emergency.Status)
	}
	if emergency.RequesterID == userID {
		return fmt.Errorf("cannot accept your own emergency")
	}

	// Verify the user is admin of this authority
	authority, err := s.authorityRepo.FindByID(ctx, authorityID)
	if err != nil {
		return fmt.Errorf("authority not found: %w", err)
	}
	if authority == nil || authority.AdminUserID == nil || *authority.AdminUserID != userID {
		return fmt.Errorf("you are not authorized to accept for this authority")
	}

	oldStatus := string(emergency.Status)

	// Accept the emergency and assign to authority
	if err := s.emergencyRepo.AcceptEmergencyForAuthority(ctx, emergencyID, userID, authorityID); err != nil {
		log.Error().Err(err).Str("id", emergencyID).Msg("Failed to accept emergency for authority")
		return err
	}

	s.logEvent(ctx, emergencyID, &userID, "accepted_for_authority", &oldStatus, strPtr("accepted"),
		map[string]any{"authority_id": authorityID, "authority_name": authority.Name})

	// Sync updated status
	updated, _ := s.emergencyRepo.FindByIDWithNames(ctx, emergencyID)
	if updated != nil {
		s.syncToFirebase(ctx, updated, "set")
	}

	log.Info().
		Str("emergency_id", emergencyID).
		Str("authority_id", authorityID).
		Str("accepted_by", userID).
		Msg("Emergency accepted for authority")
	return nil
}

// CancelAuthorityAcceptance allows an authority admin to cancel their acceptance
// and return the emergency to pending state for other authorities to accept.
func (s *EmergencyService) CancelAuthorityAcceptance(ctx context.Context, emergencyID, userID string) error {
	log := util.GetLogger()

	// Verify emergency exists and is in accepted state
	emergency, err := s.emergencyRepo.FindByID(ctx, emergencyID)
	if err != nil {
		return fmt.Errorf("emergency not found: %w", err)
	}
	if emergency.Status != model.EmergencyStatusAccepted {
		return fmt.Errorf("emergency is not in accepted state (current: %s)", emergency.Status)
	}

	// Verify the user is admin of the authority that accepted this emergency
	if emergency.AuthorityID == nil {
		return fmt.Errorf("emergency was not accepted by an authority")
	}

	authority, err := s.authorityRepo.FindByID(ctx, *emergency.AuthorityID)
	if err != nil {
		return fmt.Errorf("authority not found: %w", err)
	}
	if authority == nil || authority.AdminUserID == nil || *authority.AdminUserID != userID {
		return fmt.Errorf("only the authority admin that accepted this emergency can cancel the acceptance")
	}

	oldStatus := string(emergency.Status)

	// Cancel the acceptance - return to pending and clear authority assignment
	if err := s.emergencyRepo.CancelAuthorityAcceptance(ctx, emergencyID); err != nil {
		log.Error().Err(err).Str("id", emergencyID).Msg("Failed to cancel authority acceptance")
		return err
	}

	s.logEvent(ctx, emergencyID, &userID, "authority_acceptance_cancelled", &oldStatus, strPtr("pending"),
		map[string]any{
			"authority_id":   authority.ID,
			"authority_name": authority.Name,
			"reason":         "Authority unable to respond",
		})

	// Sync updated status
	updated, _ := s.emergencyRepo.FindByIDWithNames(ctx, emergencyID)
	if updated != nil {
		s.syncToFirebase(ctx, updated, "set")
	}

	log.Info().
		Str("emergency_id", emergencyID).
		Str("authority_id", authority.ID).
		Str("cancelled_by", userID).
		Msg("Authority acceptance cancelled, emergency returned to pending")
	return nil
}

// AssignEmergencyToTeam assigns an entire team to an emergency (not just one user).
// All team members will be able to see the emergency, but only leads can act on it.
// Team leads are notified about the assignment for their acceptance.
func (s *EmergencyService) AssignEmergencyToTeam(ctx context.Context, emergencyID, teamID, assignerID string) error {
	log := util.GetLogger()

	emergency, err := s.emergencyRepo.FindByID(ctx, emergencyID)
	if err != nil {
		return fmt.Errorf("emergency not found: %w", err)
	}
	if emergency.Status != model.EmergencyStatusAccepted {
		return fmt.Errorf("emergency must be accepted before assigning (current: %s)", emergency.Status)
	}

	members, err := s.teamRepo.FindMembers(ctx, teamID)
	if err != nil {
		return fmt.Errorf("failed to get team members: %w", err)
	}
	if len(members) == 0 {
		return fmt.Errorf("team has no members")
	}

	team, err := s.teamRepo.FindByID(ctx, teamID)
	if err != nil {
		return fmt.Errorf("failed to get team: %w", err)
	}

	oldStatus := string(emergency.Status)

	if err := s.emergencyRepo.AssignEmergency(ctx, emergencyID, teamID, assignerID); err != nil {
		log.Error().Err(err).Str("id", emergencyID).Msg("Failed to assign emergency")
		return err
	}

	memberIDs := make([]string, len(members))
	for i, m := range members {
		memberIDs[i] = m.UserID
	}

	s.logEvent(ctx, emergencyID, &assignerID, "team_assigned", &oldStatus, strPtr("assigned"),
		map[string]any{
			"assigned_team_id":   teamID,
			"assigned_team_name": team.Name,
			"team_members":       memberIDs,
			"member_count":       len(members),
		})

	updated, _ := s.emergencyRepo.FindByIDWithNames(ctx, emergencyID)
	if updated != nil {
		s.syncToFirebase(ctx, updated, "set")
	}

	if s.notificationService != nil {
		teamLeads, err := s.teamRepo.FindAdminsByTeam(ctx, teamID)
		if err != nil {
			log.Error().Err(err).Str("team_id", teamID).Msg("Failed to find team leads for notification")
		} else if len(teamLeads) > 0 {
			// Build a brand-new alert record for this team-assignment event.
			// We must NOT reuse emergency.AlertID here: the original emergency alert was
			// already broadcast to authorities and nearby users, so their notification rows
			// already exist for that alert_id. Reusing it causes HasNotification to return
			// true for those users (including team leads who are also authorities), which
			// silently skips them despite this being a completely different notification event.
			// source must be a valid UUID (alerts.source is UUID NOT NULL).
			// We use the emergencyID as the logical owner; source_type='system' marks
			// this as a system-generated event rather than a device or user alert.
			alertBuilder := NewAlertBuilder().
				WithEvent(model.AlertEventEmergency).
				WithSeverity(model.AlertSeverityCritical).
				WithSource(emergencyID).
				WithSourceType(model.AlertSourceTypeSystem).
				WithMessage(fmt.Sprintf("Emergency assigned to your team (%s) - Type: %s", team.Name, emergency.EmergencyType)).
				WithMetadata("emergency_id", emergencyID).
				WithMetadata("team_id", teamID).
				WithMetadata("team_name", team.Name)

			if emergency.AlertID != nil {
				alertBuilder = alertBuilder.WithMetadata("original_alert_id", *emergency.AlertID)
			}

			if emergency.Location != nil {
				alertBuilder = alertBuilder.WithLocation(emergency.Location.Latitude, emergency.Location.Longitude)
			}

			teamAlert := alertBuilder.Build()

			// Persist with a fresh ID so deduplication is scoped to this assignment event only.
			alertID, err := s.alertService.CreateAlertRecord(ctx, teamAlert)
			if err != nil {
				log.Error().Err(err).
					Str("emergency_id", emergencyID).
					Str("team_id", teamID).
					Msg("Failed to create team-assignment alert record; falling back to direct notify")
				// Fallback: construct a transient alert with a unique source string so the
				// deduplication key (alert_id="") at least won't match any real record.
				teamAlert.ID = ""
			} else {
				teamAlert.ID = *alertID
			}

			log.Info().
				Str("team_alert_id", teamAlert.ID).
				Str("emergency_id", emergencyID).
				Str("team_id", teamID).
				Int("team_leads", len(teamLeads)).
				Msg("Notifying team leads about assignment with fresh alert record")

			s.notificationService.NotifyTeamLeads(ctx, teamAlert, teamLeads)
		}
	}

	log.Info().
		Str("emergency_id", emergencyID).
		Str("team_id", teamID).
		Str("team_name", team.Name).
		Int("member_count", len(members)).
		Msg("Emergency assigned to team")
	return nil
}

func (s *EmergencyService) UpdateStatus(ctx context.Context, emergencyID, actorID string, newStatus model.EmergencyStatus) error {
	log := util.GetLogger()

	emergency, err := s.emergencyRepo.FindByID(ctx, emergencyID)
	if err != nil {
		return fmt.Errorf("emergency not found: %w", err)
	}
	if !emergency.Status.CanTransitionTo(newStatus) {
		return fmt.Errorf("invalid transition from %s to %s", emergency.Status, newStatus)
	}

	oldStatus := string(emergency.Status)

	if err := s.emergencyRepo.UpdateEmergencyLifecycle(ctx, emergencyID, newStatus); err != nil {
		log.Error().Err(err).Str("id", emergencyID).Msg("Failed to update lifecycle status")
		return err
	}

	s.logEvent(ctx, emergencyID, &actorID, string(newStatus), &oldStatus, strPtr(string(newStatus)), nil)

	updated, _ := s.emergencyRepo.FindByIDWithNames(ctx, emergencyID)
	if updated != nil {
		s.syncToFirebase(ctx, updated, "set")
	}

	log.Info().Str("emergency_id", emergencyID).Str("new_status", string(newStatus)).Msg("Emergency status updated")
	return nil
}

func (s *EmergencyService) ResolveEmergency(ctx context.Context, emergencyID, actorID, notes string) error {
	log := util.GetLogger()

	emergency, err := s.emergencyRepo.FindByID(ctx, emergencyID)
	if err != nil {
		return fmt.Errorf("emergency not found: %w", err)
	}
	if emergency.Status.IsTerminal() {
		return fmt.Errorf("emergency is already in terminal state: %s", emergency.Status)
	}

	oldStatus := string(emergency.Status)
	if err := s.emergencyRepo.ResolveEmergency(ctx, emergencyID, notes); err != nil {
		log.Error().Err(err).Str("id", emergencyID).Msg("Failed to resolve emergency")
		return err
	}

	s.logEvent(ctx, emergencyID, &actorID, "resolved", &oldStatus, strPtr("resolved"),
		map[string]any{"resolution_notes": notes})

	if s.dbClient != nil {
		path := fmt.Sprintf("emergencies/%s", emergencyID)
		if err := s.dbClient.Remove(ctx, path); err != nil {
			log.Error().Err(err).Str("id", emergencyID).Msg("Failed to remove from Firebase RTDB")
		}
	}

	log.Info().Str("emergency_id", emergencyID).Msg("Emergency resolved")
	return nil
}

// AcceptByTeam allows a team member to accept an assigned emergency.
// Only team leads can accept. The emergency must be in 'assigned' state.
func (s *EmergencyService) AcceptByTeam(ctx context.Context, emergencyID, userID string) error {
	log := util.GetLogger()

	emergency, err := s.emergencyRepo.FindByID(ctx, emergencyID)
	if err != nil {
		return fmt.Errorf("emergency not found: %w", err)
	}
	if emergency.Status != model.EmergencyStatusAssigned {
		return fmt.Errorf("emergency is not in assigned state (current: %s)", emergency.Status)
	}
	if emergency.AssignedToTeam == nil {
		return fmt.Errorf("emergency is not assigned to any team")
	}

	isLead, err := s.teamRepo.IsUserTeamLead(ctx, *emergency.AssignedToTeam, userID)
	if err != nil {
		return fmt.Errorf("failed to verify team membership: %w", err)
	}
	if !isLead {
		return fmt.Errorf("only team leads can accept emergencies")
	}

	if emergency.TeamAcceptedAt != nil {
		return fmt.Errorf("emergency already accepted by team")
	}

	if err := s.emergencyRepo.AcceptByTeam(ctx, emergencyID, userID); err != nil {
		log.Error().Err(err).Str("id", emergencyID).Msg("Failed to accept emergency by team")
		return err
	}

	oldStatus := string(emergency.Status)
	s.logEvent(ctx, emergencyID, &userID, "team_accepted", &oldStatus, strPtr("dispatched"), nil)

	updated, _ := s.emergencyRepo.FindByIDWithNames(ctx, emergencyID)
	if updated != nil {
		s.syncToFirebase(ctx, updated, "set")
	}

	log.Info().Str("emergency_id", emergencyID).Str("accepted_by", userID).Msg("Emergency accepted by team")
	return nil
}

// RejectByTeam allows a team member to reject an assigned emergency.
// Only team leads can reject. The emergency must be in 'assigned' state.
func (s *EmergencyService) RejectByTeam(ctx context.Context, emergencyID, userID, reason string) error {
	log := util.GetLogger()

	emergency, err := s.emergencyRepo.FindByID(ctx, emergencyID)
	if err != nil {
		return fmt.Errorf("emergency not found: %w", err)
	}
	if emergency.Status != model.EmergencyStatusAssigned {
		return fmt.Errorf("emergency is not in assigned state (current: %s)", emergency.Status)
	}
	if emergency.AssignedToTeam == nil {
		return fmt.Errorf("emergency is not assigned to any team")
	}

	isLead, err := s.teamRepo.IsUserTeamLead(ctx, *emergency.AssignedToTeam, userID)
	if err != nil {
		return fmt.Errorf("failed to verify team membership: %w", err)
	}
	if !isLead {
		return fmt.Errorf("only team leads can reject emergencies")
	}

	if emergency.TeamAcceptedAt != nil {
		return fmt.Errorf("emergency already accepted by team, cannot reject")
	}

	if err := s.emergencyRepo.RejectByTeam(ctx, emergencyID, userID, reason); err != nil {
		log.Error().Err(err).Str("id", emergencyID).Msg("Failed to reject emergency by team")
		return err
	}

	s.logEvent(ctx, emergencyID, &userID, "team_rejected", nil, nil, map[string]any{"reason": reason})

	updated, _ := s.emergencyRepo.FindByIDWithNames(ctx, emergencyID)
	if updated != nil {
		s.syncToFirebase(ctx, updated, "set")
	}

	log.Info().Str("emergency_id", emergencyID).Str("rejected_by", userID).Str("reason", reason).Msg("Emergency rejected by team")
	return nil
}

func (s *EmergencyService) AddNote(ctx context.Context, emergencyID, actorID, note string) error {
	s.logEvent(ctx, emergencyID, &actorID, "note_added", nil, nil, map[string]any{"note": note})
	return nil
}

func (s *EmergencyService) FindByID(ctx context.Context, id string) (*model.Emergency, error) {
	e, err := s.emergencyRepo.FindByID(ctx, id)
	if err != nil {
		return nil, err
	}
	// Load event log
	events, _ := s.emergencyRepo.FindEventsByEmergencyID(ctx, id)
	if events != nil {
		e.Events = events
	}
	return e, nil
}

// FindByIDWithNames returns an emergency by ID with authority and team names populated.
func (s *EmergencyService) FindByIDWithNames(ctx context.Context, id string) (*model.Emergency, error) {
	e, err := s.emergencyRepo.FindByIDWithNames(ctx, id)
	if err != nil {
		return nil, err
	}
	// Load event log
	events, _ := s.emergencyRepo.FindEventsByEmergencyID(ctx, id)
	if events != nil {
		e.Events = events
	}
	return e, nil
}

func (s *EmergencyService) FindNearby(ctx context.Context) ([]model.Emergency, error) {
	return s.emergencyRepo.FindNearby(ctx)
}

// FindForUser returns emergencies visible to a specific user based on their role and team membership.
// - Pending emergencies: Visible to all authorities within their responsible range
// - Other statuses: Only visible to the assigned authority's admin and team members
func (s *EmergencyService) FindForUser(ctx context.Context, user *model.User) ([]model.Emergency, error) {
	log := util.GetLogger()

	log.Debug().
		Str("user_id", user.ID).
		Str("role", string(user.Role)).
		Msg("[SERVICE DEBUG] FindForUser called")

	// Super admin can see all emergencies
	if user.Role == model.UserRoleSuperAdmin {
		log.Debug().Msg("[SERVICE DEBUG] User is super admin, returning all emergencies")
		return s.emergencyRepo.FindNearby(ctx)
	}

	// Admin authority: See pending emergencies in range + assigned emergencies for their authority
	if user.Role == model.UserRoleAdminAuthority {
		// Get admin's authority
		authority, err := s.authorityRepo.FindByAdminUser(ctx, user.ID)
		if err != nil {
			log.Error().Err(err).Str("user_id", user.ID).Msg("Failed to find admin authority")
			return nil, err
		}
		if authority == nil {
			// Admin not assigned to any authority, show only pending in range
			allEmergencies, err := s.emergencyRepo.FindNearby(ctx)
			if err != nil {
				return nil, err
			}
			// Filter only pending
			var pending []model.Emergency
			for _, e := range allEmergencies {
				if e.Status == model.EmergencyStatusPending {
					pending = append(pending, e)
				}
			}
			return pending, nil
		}

		allEmergencies, err := s.emergencyRepo.FindNearby(ctx)
		if err != nil {
			return nil, err
		}

		var visible []model.Emergency
		for _, e := range allEmergencies {
			// Pending emergencies visible to all
			if e.Status == model.EmergencyStatusPending {
				visible = append(visible, e)
				continue
			}

			// Non-pending: only if assigned to this authority
			if e.AuthorityID != nil && *e.AuthorityID == authority.ID {
				visible = append(visible, e)
			}
		}
		return visible, nil
	}

	// Member authority can only see emergencies assigned to their teams
	if user.Role == model.UserRoleMemberAuthority {
		log.Debug().Msg("[SERVICE DEBUG] User is member_authority")

		// Get user's teams
		teams, err := s.teamRepo.FindTeamsByUser(ctx, user.ID)
		if err != nil {
			log.Error().Err(err).Str("user_id", user.ID).Msg("[SERVICE DEBUG] Failed to find user teams")
			return nil, err
		}

		log.Debug().Int("team_count", len(teams)).Msg("[SERVICE DEBUG] Found teams for user")
		for i, t := range teams {
			log.Debug().
				Int("index", i).
				Str("team_id", t.ID).
				Str("team_name", t.Name).
				Str("my_role", func() string {
					if t.MyRole != nil {
						return string(*t.MyRole)
					}
					return "null"
				}()).
				Msg("[SERVICE DEBUG] Team details")
		}

		if len(teams) == 0 {
			log.Debug().Msg("[SERVICE DEBUG] User has no teams, returning empty")
			return []model.Emergency{}, nil
		}

		// Extract team IDs
		teamIDs := make([]string, len(teams))
		for i, team := range teams {
			teamIDs[i] = team.ID
		}

		log.Debug().Strs("team_ids", teamIDs).Msg("[SERVICE DEBUG] Looking for emergencies assigned to teams")

		// Get emergencies for these teams
		emergencies, err := s.emergencyRepo.FindByUserTeams(ctx, teamIDs)
		if err != nil {
			log.Error().Err(err).Msg("[SERVICE DEBUG] FindByUserTeams failed")
			return nil, err
		}

		log.Debug().Int("count", len(emergencies)).Msg("[SERVICE DEBUG] FindByUserTeams returned emergencies")
		return emergencies, nil
	}

	// Regular users see all (for now, can be filtered further if needed)
	return s.emergencyRepo.FindNearby(ctx)
}

// CanUserViewEmergency checks if a user can view a specific emergency.
// member_authority can only view if their team is assigned to the emergency.
func (s *EmergencyService) CanUserViewEmergency(ctx context.Context, user *model.User, emergency *model.Emergency) bool {
	// Admin and super admin can view all
	if user.HasRole(model.UserRoleAdminAuthority) {
		return true
	}

	// Member authority can only view if their team is assigned
	if user.Role == model.UserRoleMemberAuthority {
		if emergency.AssignedToTeam == nil || *emergency.AssignedToTeam == "" {
			return false
		}

		// Check if user belongs to the assigned team
		role, err := s.teamRepo.GetTeamMemberRole(ctx, *emergency.AssignedToTeam, user.ID)
		if err != nil {
			return false
		}
		return role != "" // User is a member of the assigned team
	}

	// Regular users can view all emergencies
	return true
}

// CanUserActOnEmergency checks if a user can take actions (resolve, update status) on an emergency.
// Only team leads/admins can act, not regular members.
func (s *EmergencyService) CanUserActOnEmergency(ctx context.Context, user *model.User, emergency *model.Emergency) bool {
	// Admin and super admin can act on all
	if user.HasRole(model.UserRoleAdminAuthority) {
		return true
	}

	// Member authority can only act if they are lead/admin of the assigned team
	if user.Role == model.UserRoleMemberAuthority {
		if emergency.AssignedToTeam == nil || *emergency.AssignedToTeam == "" {
			return false
		}

		isLead, err := s.teamRepo.IsUserTeamLead(ctx, *emergency.AssignedToTeam, user.ID)
		if err != nil {
			return false
		}
		return isLead
	}

	// Regular users cannot act on emergencies
	return false
}

func (s *EmergencyService) FindRecentByUser(ctx context.Context, firebaseUID string, minute int) (*model.Emergency, error) {
	log := util.GetLogger()

	emergency, err := s.emergencyRepo.FindRecentByUser(ctx, firebaseUID, minute)
	if err != nil {
		return nil, err
	}
	if emergency == nil {
		return nil, nil
	}

	// Inline expiry check (pending only)
	if emergency.Status == model.EmergencyStatusPending && time.Now().After(emergency.ExpiresAt) {
		log.Info().Str("emergency_id", emergency.ID).Msg("Emergency expired, marking")
		oldStatus := string(emergency.Status)
		emergency.Status = model.EmergencyStatusExpired
		s.emergencyRepo.UpdateStatus(ctx, emergency.ID, model.EmergencyStatusExpired)
		s.logEvent(ctx, emergency.ID, nil, "expired", &oldStatus, strPtr("expired"), nil)
		s.syncToFirebase(ctx, emergency, "delete")
		return nil, nil
	}

	return emergency, nil
}

func (s *EmergencyService) GetDashboardStats(ctx context.Context) (*repository.EmergencyStats, error) {
	return s.emergencyRepo.GetDashboardStats(ctx)
}

func (s *EmergencyService) GetEventLog(ctx context.Context, emergencyID string) ([]model.EmergencyEvent, error) {
	return s.emergencyRepo.FindEventsByEmergencyID(ctx, emergencyID)
}

func (s *EmergencyService) StartExpiryWorker(ctx context.Context) {
	log := util.GetLogger()
	log.Info().Msg("Starting emergency expiry background worker - only expires PENDING emergencies")

	ticker := time.NewTicker(1 * time.Minute)
	go func() {
		s.expirePendingEmergencies(ctx)
		for {
			select {
			case <-ticker.C:
				s.expirePendingEmergencies(ctx)
			case <-ctx.Done():
				ticker.Stop()
				log.Info().Msg("Emergency expiry worker stopped")
				return
			}
		}
	}()
}

// expirePendingEmergencies only expires PENDING emergencies that have passed their time limit.
// Non-pending emergencies (accepted, assigned, on_scene, etc.) are NEVER expired by this worker.
// They remain active until manually resolved or cancelled.
func (s *EmergencyService) expirePendingEmergencies(ctx context.Context) {
	log := util.GetLogger()

	// Only find PENDING emergencies that have expired
	emergencies, err := s.emergencyRepo.FindExpiredPendingEmergencies(ctx, EmergencyExpiryMinutes)
	if err != nil {
		log.Error().Err(err).Msg("Failed to find expired pending emergencies")
		return
	}
	if len(emergencies) == 0 {
		return
	}

	log.Info().Int("count", len(emergencies)).Msg("Expiring pending emergencies")

	for _, emergency := range emergencies {
		// Double-check status before expiring (safety)
		if emergency.Status != model.EmergencyStatusPending {
			log.Warn().
				Str("emergency_id", emergency.ID).
				Str("status", string(emergency.Status)).
				Msg("Skipping non-pending emergency in expiry worker")
			continue
		}

		oldStatus := string(emergency.Status)
		if err := s.emergencyRepo.UpdateStatus(ctx, emergency.ID, model.EmergencyStatusExpired); err != nil {
			log.Error().Err(err).Str("id", emergency.ID).Msg("Failed to expire emergency")
			continue
		}

		s.logEvent(ctx, emergency.ID, nil, "expired", &oldStatus, strPtr("expired"), nil)

		emergency.Status = model.EmergencyStatusExpired
		s.syncToFirebase(ctx, emergency, "delete")

		log.Info().
			Str("emergency_id", emergency.ID).
			Msg("Pending emergency expired and marked as expired")
	}
}

// --- Helpers ---
func (s *EmergencyService) syncToFirebase(ctx context.Context, emergency *model.Emergency, action string) {
	if s.dbClient == nil {
		return
	}
	log := util.GetLogger()
	switch action {
	case "set":
		path := fmt.Sprintf("emergencies/%s/info", emergency.ID)
		if err := s.dbClient.Set(ctx, path, emergency); err != nil {
			log.Error().Err(err).Str("id", emergency.ID).Msg("Failed to sync to Firebase RTDB (SET)")
		}
		break
	case "delete":
		path := fmt.Sprintf("emergencies/%s", emergency.ID)
		if err := s.dbClient.Remove(ctx, path); err != nil {
			log.Error().Err(err).Str("id", emergency.ID).Msg("Failed to sync to Firebase RTDB (DELETE)")
		}
		break
	}
}

func (s *EmergencyService) logEvent(ctx context.Context, emergencyID string, actorID *string, eventType string, oldStatus, newStatus *string, metadata map[string]any) {
	event := &model.EmergencyEvent{
		EmergencyID: emergencyID,
		ActorID:     actorID,
		EventType:   eventType,
		OldStatus:   oldStatus,
		NewStatus:   newStatus,
		Metadata:    metadata,
	}
	if err := s.emergencyRepo.CreateEvent(ctx, event); err != nil {
		log := util.GetLogger()
		log.Error().Err(err).Str("emergency_id", emergencyID).Str("event", eventType).Msg("Failed to log event")
	}
}

func strPtr(s string) *string {
	return &s
}
