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

// EmergencyService manages the full lifecycle of emergency incidents from
// creation through resolution. It coordinates alert dispatch, team
// assignments, authority acceptance, and real-time synchronisation with
// Firebase Realtime Database for mobile clients.
//
// The service also runs a background expiry worker that automatically marks
// pending emergencies as expired after a configurable timeout.
type EmergencyService struct {
	dbClient            *client.DatabaseClient
	emergencyRepo       *repository.EmergencyRepository
	teamRepo            *repository.TeamRepository
	authorityRepo       *repository.AuthorityRepository
	alertService        *AlertService
	notificationService *NotificationService
}

// NewEmergencyService creates a new EmergencyService with all required dependencies.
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

// EmergencyExpiryMinutes is the maximum age a pending emergency may reach
// before the background expiry worker marks it as expired.
const EmergencyExpiryMinutes = 30

// CreateEmergency persists a new emergency record and logs the creation event.
// Returns the source identifier used for alert correlation.
func (s *EmergencyService) CreateEmergency(ctx context.Context, emergency *model.Emergency) (string, error) {
	log := util.GetLogger()

	source, err := s.emergencyRepo.CreateEmergency(ctx, emergency)
	if err != nil {
		log.Error().Err(err).Msg("Failed to create emergency")
		return "", err
	}

	s.logEvent(ctx, emergency.ID, &source, "created", nil, strPtr(string(emergency.Status)), nil)

	return source, nil
}

// TriggerEmergency is the end-to-end emergency creation flow: it creates the
// emergency record, builds a critical-severity alert, dispatches notifications
// to nearby users and authorities, and syncs the state to Firebase RTDB.
// The operation includes rollback logic that cleans up created resources if a
// downstream step fails.
func (s *EmergencyService) TriggerEmergency(ctx context.Context, firebaseUID, requesterUserID, message string, emergencyType model.EmergencyType, numberOfPeople int, location model.Location) error {
	log := util.GetLogger()
	if err := ctx.Err(); err != nil {
		return err
	}

	recent, err := s.emergencyRepo.FindRecentByUser(ctx, firebaseUID, int(EmergencyExpiryMinutes))
	if err != nil {
		log.Error().Err(err).Str("firebase_uid", firebaseUID).Msg("Failed to check recent emergency")
		return fmt.Errorf("failed to check recent emergency: %w", err)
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

	rollbackNeeded := true
	createdAlertID := ""
	defer func() {
		if !rollbackNeeded {
			return
		}
		s.rollbackFailedTrigger(emergency.ID, createdAlertID)
	}()

	log.Info().Str("firebase_uid", firebaseUID).Str("emergency_id", emergency.ID).Msg("Emergency created, triggering alert")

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
	if id != nil {
		createdAlertID = *id
		alert.ID = createdAlertID
	}
	if err != nil {
		log.Error().Err(err).Str("emergency_id", emergency.ID).Msg("Failed to create emergency alert")
		return fmt.Errorf("failed to create emergency alert: %w", err)
	}

	if err := s.emergencyRepo.UpdateEmergencyAlertID(ctx, emergency.ID, alert.ID); err != nil {
		log.Error().Err(err).Str("emergency_id", emergency.ID).Msg("Failed to link alert to emergency")
		return fmt.Errorf("failed to link emergency alert: %w", err)
	}
	emergency.AlertID = &alert.ID

	if err := s.syncEmergencyStrict(ctx, emergency); err != nil {
		log.Error().Err(err).Str("emergency_id", emergency.ID).Msg("Failed to sync emergency to Firebase RTDB")
		return fmt.Errorf("failed to sync emergency: %w", err)
	}

	rollbackNeeded = false
	log.Info().Str("alert_id", alert.ID).Str("emergency_id", emergency.ID).Msg("Emergency alert dispatched")
	return nil
}

// CancelEmergency permanently deletes a pending emergency created by the
// given user, removing it from both the database and Firebase RTDB.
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

	if err := s.emergencyRepo.Delete(ctx, emergency.ID); err != nil {
		log.Error().Err(err).Str("emergency_id", emergency.ID).Msg("Failed to delete emergency")
		return err
	}

	if s.dbClient != nil {
		path := fmt.Sprintf("emergencies/%s", emergency.ID)
		if err := s.dbClient.Remove(ctx, path); err != nil {
			log.Error().Err(err).Str("id", emergency.ID).Msg("Failed to remove from Firebase RTDB")
		}
	}

	log.Info().Str("emergency_id", emergency.ID).Msg("Emergency permanently deleted by user cancellation")
	return nil
}

// AcceptEmergency transitions an emergency from pending to accepted status.
// The requester cannot accept their own emergency.
func (s *EmergencyService) AcceptEmergency(ctx context.Context, emergencyID, userID string, teamID *string) error {
	log := util.GetLogger()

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

	s.logEvent(ctx, emergencyID, &userID, "accepted", &oldStatus, strPtr("accepted"), nil)

	updated, _ := s.emergencyRepo.FindByIDWithNames(ctx, emergencyID)
	if updated != nil {
		s.syncToFirebase(ctx, updated, "set")
	}

	log.Info().Str("emergency_id", emergencyID).Str("accepted_by", userID).Msg("Emergency accepted")
	return nil
}

// AcceptEmergencyForAuthority accepts an emergency on behalf of an authority.
// The caller must be the assigned admin of the specified authority.
func (s *EmergencyService) AcceptEmergencyForAuthority(ctx context.Context, emergencyID, userID, authorityID string) error {
	log := util.GetLogger()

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

	authority, err := s.authorityRepo.FindByID(ctx, authorityID)
	if err != nil {
		return fmt.Errorf("authority not found: %w", err)
	}
	if authority == nil || authority.AdminUserID == nil || *authority.AdminUserID != userID {
		return fmt.Errorf("you are not authorized to accept for this authority")
	}

	oldStatus := string(emergency.Status)

	if err := s.emergencyRepo.AcceptEmergencyForAuthority(ctx, emergencyID, userID, authorityID); err != nil {
		log.Error().Err(err).Str("id", emergencyID).Msg("Failed to accept emergency for authority")
		return err
	}

	s.logEvent(ctx, emergencyID, &userID, "accepted_for_authority", &oldStatus, strPtr("accepted"),
		map[string]any{"authority_id": authorityID, "authority_name": authority.Name})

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

// CancelAuthorityAcceptance reverts an authority-level acceptance, returning
// the emergency to pending status. Only the responder admin who originally
// accepted may cancel.
func (s *EmergencyService) CancelAuthorityAcceptance(ctx context.Context, emergencyID, userID string) error {
	log := util.GetLogger()

	emergency, err := s.emergencyRepo.FindByID(ctx, emergencyID)
	if err != nil {
		return fmt.Errorf("emergency not found: %w", err)
	}
	if emergency.Status != model.EmergencyStatusAccepted {
		return fmt.Errorf("emergency is not in accepted state (current: %s)", emergency.Status)
	}
	if emergency.AuthorityID == nil {
		return fmt.Errorf("emergency was not accepted by an authority")
	}

	authority, err := s.authorityRepo.FindByID(ctx, *emergency.AuthorityID)
	if err != nil {
		return fmt.Errorf("authority not found: %w", err)
	}
	if authority == nil || authority.AdminUserID == nil || *authority.AdminUserID != userID {
		return fmt.Errorf("only the responder admin that accepted this emergency can cancel the acceptance")
	}

	oldStatus := string(emergency.Status)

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

// AssignEmergencyToTeam assigns a response team to an emergency. It may be
// called multiple times to assign additional teams. The first assignment
// transitions the emergency from accepted to assigned. Each invocation notifies
// the team leads via a dedicated alert.
func (s *EmergencyService) AssignEmergencyToTeam(ctx context.Context, emergencyID, teamID, assignerID string) error {
	log := util.GetLogger()

	emergency, err := s.emergencyRepo.FindByID(ctx, emergencyID)
	if err != nil {
		return fmt.Errorf("emergency not found: %w", err)
	}
	if emergency.Status != model.EmergencyStatusAccepted &&
		emergency.Status != model.EmergencyStatusAssigned &&
		emergency.Status != model.EmergencyStatusDispatched {
		return fmt.Errorf("emergency must be accepted/assigned/dispatched before assigning teams (current: %s)", emergency.Status)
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

	// Update emergency status (accepted -> assigned on first team; no-op if already assigned/dispatched)
	if err := s.emergencyRepo.AssignEmergency(ctx, emergencyID, assignerID); err != nil {
		log.Error().Err(err).Str("id", emergencyID).Msg("Failed to assign emergency")
		return err
	}

	// Create the team assignment record
	if err := s.emergencyRepo.CreateTeamAssignment(ctx, emergencyID, teamID, assignerID); err != nil {
		log.Error().Err(err).Str("id", emergencyID).Str("team_id", teamID).Msg("Failed to create team assignment")
		return err
	}

	memberIDs := make([]string, len(members))
	for i, m := range members {
		memberIDs[i] = m.UserID
	}

	newStatus := "assigned"
	if emergency.Status == model.EmergencyStatusDispatched {
		newStatus = "dispatched"
	}
	s.logEvent(ctx, emergencyID, &assignerID, "team_assigned", &oldStatus, strPtr(newStatus),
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

	// Notify team leads
	if s.notificationService != nil {
		teamLeads, err := s.teamRepo.FindAdminsByTeam(ctx, teamID)
		if err != nil {
			log.Error().Err(err).Str("team_id", teamID).Msg("Failed to find team leads for notification")
		} else if len(teamLeads) > 0 {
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

			alertID, err := s.alertService.CreateAlertRecord(ctx, teamAlert)
			if err != nil {
				log.Error().Err(err).Msg("Failed to create team-assignment alert record")
				teamAlert.ID = ""
			} else {
				teamAlert.ID = *alertID
			}

			s.notificationService.NotifyTeamLeads(ctx, teamAlert, teamLeads)
		}
	}

	log.Info().
		Str("emergency_id", emergencyID).
		Str("team_id", teamID).
		Str("team_name", team.Name).
		Msg("Team assigned to emergency")
	return nil
}

// UpdateStatus transitions an emergency to a new lifecycle status, validating
// that the transition is permitted by the state machine.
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

// ResolveEmergency marks an emergency as resolved with the provided notes and
// removes it from Firebase RTDB.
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

// AcceptByTeam allows a team lead to accept their team's assignment to an
// emergency. The first accepted team transitions the status from assigned to
// dispatched.
func (s *EmergencyService) AcceptByTeam(ctx context.Context, emergencyID, teamID, userID string) error {
	log := util.GetLogger()

	emergency, err := s.emergencyRepo.FindByID(ctx, emergencyID)
	if err != nil {
		return fmt.Errorf("emergency not found: %w", err)
	}
	if emergency.Status != model.EmergencyStatusAssigned && emergency.Status != model.EmergencyStatusDispatched {
		return fmt.Errorf("emergency is not in assigned/dispatched state (current: %s)", emergency.Status)
	}

	isLead, err := s.teamRepo.IsUserTeamLead(ctx, teamID, userID)
	if err != nil {
		return fmt.Errorf("failed to verify team membership: %w", err)
	}
	if !isLead {
		return fmt.Errorf("only team leads can accept emergencies")
	}

	// Accept the team assignment
	if err := s.emergencyRepo.AcceptTeamAssignment(ctx, emergencyID, teamID, userID); err != nil {
		log.Error().Err(err).Str("id", emergencyID).Str("team_id", teamID).Msg("Failed to accept team assignment")
		return err
	}

	// Transition emergency to dispatched if first acceptance
	if emergency.Status == model.EmergencyStatusAssigned {
		if err := s.emergencyRepo.DispatchEmergency(ctx, emergencyID); err != nil {
			log.Error().Err(err).Str("id", emergencyID).Msg("Failed to dispatch emergency")
		}
	}

	oldStatus := string(emergency.Status)
	s.logEvent(ctx, emergencyID, &userID, "team_accepted", &oldStatus, strPtr("dispatched"),
		map[string]any{"team_id": teamID})

	updated, _ := s.emergencyRepo.FindByIDWithNames(ctx, emergencyID)
	if updated != nil {
		s.syncToFirebase(ctx, updated, "set")
	}

	log.Info().Str("emergency_id", emergencyID).Str("team_id", teamID).Str("accepted_by", userID).Msg("Team accepted emergency")
	return nil
}

// RejectByTeam allows a team lead to reject their team's assignment with a
// reason string that is recorded in the event log.
func (s *EmergencyService) RejectByTeam(ctx context.Context, emergencyID, teamID, userID, reason string) error {
	log := util.GetLogger()

	emergency, err := s.emergencyRepo.FindByID(ctx, emergencyID)
	if err != nil {
		return fmt.Errorf("emergency not found: %w", err)
	}
	if emergency.Status != model.EmergencyStatusAssigned && emergency.Status != model.EmergencyStatusDispatched {
		return fmt.Errorf("emergency is not in assigned/dispatched state (current: %s)", emergency.Status)
	}

	isLead, err := s.teamRepo.IsUserTeamLead(ctx, teamID, userID)
	if err != nil {
		return fmt.Errorf("failed to verify team membership: %w", err)
	}
	if !isLead {
		return fmt.Errorf("only team leads can reject emergencies")
	}

	if err := s.emergencyRepo.RejectTeamAssignment(ctx, emergencyID, teamID, userID, reason); err != nil {
		log.Error().Err(err).Str("id", emergencyID).Str("team_id", teamID).Msg("Failed to reject team assignment")
		return err
	}

	s.logEvent(ctx, emergencyID, &userID, "team_rejected", nil, nil,
		map[string]any{"team_id": teamID, "reason": reason})

	updated, _ := s.emergencyRepo.FindByIDWithNames(ctx, emergencyID)
	if updated != nil {
		s.syncToFirebase(ctx, updated, "set")
	}

	log.Info().Str("emergency_id", emergencyID).Str("team_id", teamID).Str("rejected_by", userID).Str("reason", reason).Msg("Team rejected emergency")
	return nil
}

// AddNote appends a free-text note to the emergency event log.
func (s *EmergencyService) AddNote(ctx context.Context, emergencyID, actorID, note string) error {
	return s.logEvent(ctx, emergencyID, &actorID, "note_added", nil, nil, map[string]any{"note": note})
}

// FindByID returns an emergency by ID, including its event log and team
// assignments.
func (s *EmergencyService) FindByID(ctx context.Context, id string) (*model.Emergency, error) {
	e, err := s.emergencyRepo.FindByID(ctx, id)
	if err != nil {
		return nil, err
	}
	events, _ := s.emergencyRepo.FindEventsByEmergencyID(ctx, id)
	if events != nil {
		e.Events = events
	}
	if err := s.emergencyRepo.LoadTeamAssignmentsForOne(ctx, e); err != nil {
		log := util.GetLogger()
		log.Error().Err(err).Msg("Failed to load team assignments")
	}
	return e, nil
}

// FindByIDWithNames returns an emergency with joined display names for related
// entities (requester, authority, team).
func (s *EmergencyService) FindByIDWithNames(ctx context.Context, id string) (*model.Emergency, error) {
	e, err := s.emergencyRepo.FindByIDWithNames(ctx, id)
	if err != nil {
		return nil, err
	}
	events, _ := s.emergencyRepo.FindEventsByEmergencyID(ctx, id)
	if events != nil {
		e.Events = events
	}
	// Team assignments already loaded by FindByIDWithNames
	return e, nil
}

// FindNearby returns all emergencies within the system's configured geofence.
func (s *EmergencyService) FindNearby(ctx context.Context) ([]model.Emergency, error) {
	return s.emergencyRepo.FindNearby(ctx)
}

// FindForUser returns emergencies visible to the given user based on their role:
// admins see all nearby, responder_admins see pending + their authority's,
// responders see their teams', and regular users see all nearby.
func (s *EmergencyService) FindForUser(ctx context.Context, user *model.User) ([]model.Emergency, error) {
	log := util.GetLogger()

	if user.Role == model.UserRoleAdmin {
		return s.emergencyRepo.FindNearby(ctx)
	}

	if user.Role == model.UserRoleResponderAdmin {
		authority, err := s.authorityRepo.FindByAdminUser(ctx, user.ID)
		if err != nil {
			log.Error().Err(err).Str("user_id", user.ID).Msg("Failed to find responder admin")
			return nil, err
		}
		if authority == nil {
			allEmergencies, err := s.emergencyRepo.FindNearby(ctx)
			if err != nil {
				return nil, err
			}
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
			if e.Status == model.EmergencyStatusPending {
				visible = append(visible, e)
				continue
			}
			if e.AuthorityID != nil && *e.AuthorityID == authority.ID {
				visible = append(visible, e)
			}
		}
		return visible, nil
	}

	if user.Role == model.UserRoleResponder {
		teams, err := s.teamRepo.FindTeamsByUser(ctx, user.ID)
		if err != nil {
			return nil, err
		}
		if len(teams) == 0 {
			return []model.Emergency{}, nil
		}

		teamIDs := make([]string, len(teams))
		for i, team := range teams {
			teamIDs[i] = team.ID
		}

		return s.emergencyRepo.FindByUserTeams(ctx, teamIDs)
	}

	return s.emergencyRepo.FindNearby(ctx)
}

// CanUserViewEmergency checks whether the user has read access to the given
// emergency. Responder admins always have access; responders only see emergencies
// assigned to teams they belong to.
func (s *EmergencyService) CanUserViewEmergency(ctx context.Context, user *model.User, emergency *model.Emergency) bool {
	if user.HasRole(model.UserRoleResponderAdmin) {
		return true
	}

	if user.Role == model.UserRoleResponder {
		// Check if user belongs to any team assigned to this emergency
		teams, err := s.teamRepo.FindTeamsByUser(ctx, user.ID)
		if err != nil {
			return false
		}
		for _, team := range teams {
			for _, ta := range emergency.TeamAssignments {
				if ta.TeamID == team.ID {
					return true
				}
			}
		}
		return false
	}

	return true
}

// CanUserActOnEmergency checks whether the user can perform write operations
// (accept, reject, resolve, etc.) on the given emergency. Only team leads of
// assigned teams and responder_admins may act.
func (s *EmergencyService) CanUserActOnEmergency(ctx context.Context, user *model.User, emergency *model.Emergency) bool {
	if user.HasRole(model.UserRoleResponderAdmin) {
		return true
	}

	if user.Role == model.UserRoleResponder {
		// Check if user is lead of any team assigned to this emergency
		for _, ta := range emergency.TeamAssignments {
			isLead, err := s.teamRepo.IsUserTeamLead(ctx, ta.TeamID, user.ID)
			if err == nil && isLead {
				return true
			}
		}
		return false
	}

	return false
}

// FindRecentByUser returns the most recent emergency for a Firebase user within
// the given minute window. Automatically expires stale pending emergencies.
func (s *EmergencyService) FindRecentByUser(ctx context.Context, firebaseUID string, minute int) (*model.Emergency, error) {
	log := util.GetLogger()

	emergency, err := s.emergencyRepo.FindRecentByUser(ctx, firebaseUID, minute)
	if err != nil {
		return nil, err
	}
	if emergency == nil {
		return nil, nil
	}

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

// GetDashboardStats returns aggregated emergency statistics for the dashboard.
func (s *EmergencyService) GetDashboardStats(ctx context.Context) (*repository.EmergencyStats, error) {
	return s.emergencyRepo.GetDashboardStats(ctx)
}

// GetEventLog returns the full audit trail of events for an emergency.
func (s *EmergencyService) GetEventLog(ctx context.Context, emergencyID string) ([]model.EmergencyEvent, error) {
	return s.emergencyRepo.FindEventsByEmergencyID(ctx, emergencyID)
}

// StartExpiryWorker launches a background goroutine that periodically checks
// for pending emergencies older than EmergencyExpiryMinutes and marks them as
// expired. The worker respects context cancellation for graceful shutdown.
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

// expirePendingEmergencies finds and expires all pending emergencies that have
// exceeded the configured timeout.
func (s *EmergencyService) expirePendingEmergencies(ctx context.Context) {
	log := util.GetLogger()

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
		if emergency.Status != model.EmergencyStatusPending {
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
	}
}

// syncEmergencyStrict writes the emergency to Firebase RTDB and returns an error
// on failure (used during the critical creation path).
func (s *EmergencyService) syncEmergencyStrict(ctx context.Context, emergency *model.Emergency) error {
	if s.dbClient == nil {
		return nil
	}

	path := fmt.Sprintf("emergencies/%s/info", emergency.ID)
	if err := s.dbClient.Set(ctx, path, emergency); err != nil {
		return err
	}

	return nil
}

// rollbackFailedTrigger cleans up resources created during a failed
// TriggerEmergency call, deleting the alert, emergency, and RTDB entry.
func (s *EmergencyService) rollbackFailedTrigger(emergencyID, alertID string) {
	log := util.GetLogger()

	rollbackCtx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()

	if alertID != "" && s.alertService != nil {
		if err := s.alertService.DeleteAlert(rollbackCtx, alertID); err != nil {
			log.Error().Err(err).Str("alert_id", alertID).Msg("Failed to rollback alert")
		}
	}

	if emergencyID != "" {
		if err := s.emergencyRepo.Delete(rollbackCtx, emergencyID); err != nil {
			log.Error().Err(err).Str("emergency_id", emergencyID).Msg("Failed to rollback emergency")
		}
	}

	if s.dbClient != nil && emergencyID != "" {
		path := fmt.Sprintf("emergencies/%s", emergencyID)
		if err := s.dbClient.Remove(rollbackCtx, path); err != nil {
			log.Error().Err(err).Str("emergency_id", emergencyID).Msg("Failed to rollback Firebase RTDB emergency")
		}
	}
}

// --- Helpers ---

// syncToFirebase writes ("set") or removes ("delete") the emergency data in
// Firebase RTDB based on the specified action.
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
	case "delete":
		path := fmt.Sprintf("emergencies/%s", emergency.ID)
		if err := s.dbClient.Remove(ctx, path); err != nil {
			log.Error().Err(err).Str("id", emergency.ID).Msg("Failed to sync to Firebase RTDB (DELETE)")
		}
	}
}

// logEvent appends a structured event entry to the emergency's audit trail.
func (s *EmergencyService) logEvent(ctx context.Context, emergencyID string, actorID *string, eventType string, oldStatus, newStatus *string, metadata map[string]any) error {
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
		return err
	}
	return nil
}

// strPtr is a helper that returns a pointer to the given string literal.
func strPtr(s string) *string {
	return &s
}
