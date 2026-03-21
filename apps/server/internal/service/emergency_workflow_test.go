package service_test

import (
	"context"
	"os"
	"testing"

	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/joho/godotenv"
)

// setupTestDB connects to the database for testing.
// Requires DATABASE_URL to be set in environment.
func setupTestDB(t *testing.T) (*pgxpool.Pool, func()) {
	_ = godotenv.Load("../../.env")
	dbURL := os.Getenv("DATABASE_URL")
	if dbURL == "" {
		t.Skip("Skipping integration test: DATABASE_URL not set")
	}

	ctx := context.Background()
	pool, err := pgxpool.New(ctx, dbURL)
	if err != nil {
		t.Fatalf("Failed to connect to DB: %v", err)
	}

	return pool, func() { pool.Close() }
}

func TestEmergencyWorkflow(t *testing.T) {
	db, cleanup := setupTestDB(t)
	defer cleanup()

	engine := NewTestEngine(t, db)

	// --- Setup Test Data ---
	operator := engine.NewUser("OperatorAlice").Role("responder_admin").Save()
	lead := engine.NewUser("LeadCat").Role("responder").Save()
	lead2 := engine.NewUser("LeadFox").Role("responder").Save()
	citizen := engine.NewUser("CitizenDog").Role("user").Save()

	authority := engine.NewAuthority("Central Command").WithAdmin(operator).Save()
	team := operator.CreateTeam(authority, "Rescue Alpha")
	operator.AssignUserToTeam(team, lead, "lead")

	team2 := operator.CreateTeam(authority, "Rescue Bravo")
	operator.AssignUserToTeam(team2, lead2, "lead")
	// Shared fixture graph keeps scenarios comparable across state transitions.

	// --- Workflows ---

	t.Run("Happy Path: pending -> accepted -> assigned -> dispatched -> resolved", func(t *testing.T) {
		req := citizen.RequestEmergency("Flood at my house")
		req.AssertStatus("pending")

		operator.AcceptEmergency(req, authority)
		req.AssertStatus("accepted")

		engine.TrackingChannel.Reset()
		operator.AssignToTeam(req, team)
		req.AssertStatus("assigned")
		engine.AssertUserNotified(lead.ID, "team assignment - happy path")

		lead.AcceptTeamAssignment(req, team)
		req.AssertStatus("dispatched")

		lead.Resolve(req, "All clear")
		req.AssertStatus("resolved")
	})

	t.Run("Cancellation: pending -> deleted by user", func(t *testing.T) {
		req := citizen.RequestEmergency("Medical issue")
		req.AssertStatus("pending")

		citizen.CancelEmergencyRequest(req)

		// The emergency is permanently deleted upon user cancellation.
		_, err := engine.EmergencyRepo.FindByID(engine.ctx, req.ID)
		if err == nil {
			t.Errorf("Expected emergency %s to be deleted, but it was found", req.ID)
		}
	})

	t.Run("Reject Assignment: team rejects, stays assigned for reassignment", func(t *testing.T) {
		req := citizen.RequestEmergency("Evacuation needed")
		req.AssertStatus("pending")

		operator.AcceptEmergency(req, authority)
		engine.TrackingChannel.Reset()
		operator.AssignToTeam(req, team)
		req.AssertStatus("assigned")
		engine.AssertUserNotified(lead.ID, "team assignment - reject workflow")

		lead.RejectTeamAssignment(req, team, "Not enough equipment")

		// After rejection, the emergency stays in 'assigned' state.
		// The team assignment record is marked 'rejected' in the junction table.
		req.AssertStatus("assigned")
	})

	t.Run("Authority Cancellation: accepted -> back to pending", func(t *testing.T) {
		req := citizen.RequestEmergency("Trapped")
		req.AssertStatus("pending")

		operator.AcceptEmergency(req, authority)
		req.AssertStatus("accepted")

		operator.CancelAuthorityAcceptance(req)

		// After operator cancels authority acceptance, it goes back to 'pending'.
		req.AssertStatus("pending")
	})

	t.Run("Multi-team: assign 2 teams, first accepts dispatches, second rejects", func(t *testing.T) {
		req := citizen.RequestEmergency("Major flooding")
		req.AssertStatus("pending")

		operator.AcceptEmergency(req, authority)
		req.AssertStatus("accepted")

		// Assign first team
		engine.TrackingChannel.Reset()
		operator.AssignToTeam(req, team)
		req.AssertStatus("assigned")
		engine.AssertUserNotified(lead.ID, "team1 assignment")

		// Assign second team (additional assignment while in 'assigned' state)
		engine.TrackingChannel.Reset()
		operator.AssignToTeam(req, team2)
		req.AssertStatus("assigned") // stays assigned
		engine.AssertUserNotified(lead2.ID, "team2 assignment")

		// First team accepts -> emergency transitions to dispatched
		lead.AcceptTeamAssignment(req, team)
		req.AssertStatus("dispatched")

		// Second team rejects -> emergency stays dispatched (first team already accepted)
		lead2.RejectTeamAssignment(req, team2, "Too far away")
		req.AssertStatus("dispatched")

		// First team resolves
		lead.Resolve(req, "Area secured")
		req.AssertStatus("resolved")
	})

	t.Run("Multi-team: both teams accept then resolve", func(t *testing.T) {
		req := citizen.RequestEmergency("Large-scale evacuation")
		req.AssertStatus("pending")

		operator.AcceptEmergency(req, authority)
		operator.AssignToTeam(req, team)
		operator.AssignToTeam(req, team2)
		req.AssertStatus("assigned")

		// First team accepts -> dispatched
		lead.AcceptTeamAssignment(req, team)
		req.AssertStatus("dispatched")

		// Second team also accepts -> stays dispatched
		lead2.AcceptTeamAssignment(req, team2)
		req.AssertStatus("dispatched")

		lead.Resolve(req, "All people evacuated")
		req.AssertStatus("resolved")
	})
}
