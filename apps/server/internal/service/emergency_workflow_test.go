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

	// Initialize the test engine
	engine := NewTestEngine(t, db)

	// --- Setup Test Data ---
	// admin := engine.NewUser("AdminBob").Role("super_admin").Save()
	operator := engine.NewUser("OperatorAlice").Role("admin_authority").Save()
	lead := engine.NewUser("LeadCat").Role("member_authority").Save()
	citizen := engine.NewUser("CitizenDog").Role("user").Save()

	authority := engine.NewAuthority("Central Command").WithAdmin(operator).Save()
	team := operator.CreateTeam(authority, "Rescue Alpha")
	operator.AssignUserToTeam(team, lead, "lead")

	// --- Workflows ---

	t.Run("Happy Path: requested -> accepted -> assigned -> dispatched -> on_scene -> resolved", func(t *testing.T) {
		req := citizen.RequestEmergency("Flood at my house")
		req.AssertStatus("pending")

		operator.AcceptEmergency(req, authority)
		req.AssertStatus("accepted")

		engine.TrackingChannel.Reset()
		operator.AssignToTeam(req, team)
		req.AssertStatus("assigned")
		// The team lead must be notified so they can accept/reject from push notification or in-app dialog.
		engine.AssertUserNotified(lead.ID, "team assignment - happy path")

		lead.AcceptTeamAssignment(req)
		req.AssertStatus("dispatched")

		lead.ArriveOnScene(req)
		req.AssertStatus("on_scene")

		lead.Resolve(req, "All clear")
		req.AssertStatus("resolved")
	})

	t.Run("Cancellation Workflow: requested -> cancelled", func(t *testing.T) {
		req := citizen.RequestEmergency("Medical issue")
		req.AssertStatus("pending")

		citizen.CancelEmergencyRequest(req)

		// The emergency is permanently deleted upon user cancellation.
		_, err := engine.EmergencyRepo.FindByID(engine.ctx, req.ID)
		if err == nil {
			t.Errorf("Expected emergency %s to be deleted, but it was found", req.ID)
		}
	})

	t.Run("Reject Assignment Workflow: requested -> accepted -> assigned -> rejected(by team lead)", func(t *testing.T) {
		req := citizen.RequestEmergency("Evacuation needed")
		req.AssertStatus("pending")

		operator.AcceptEmergency(req, authority)
		engine.TrackingChannel.Reset()
		operator.AssignToTeam(req, team)
		req.AssertStatus("assigned")
		// The team lead must be notified on every assignment, including re-assignments after rejection.
		engine.AssertUserNotified(lead.ID, "team assignment - reject workflow")

		lead.RejectTeamAssignment(req, "Not enough equipment")

		// After rejection, the emergency stays in 'assigned' state,
		// but the team assignment fields are cleared, awaiting reassignment by operator.
		req.AssertStatus("assigned")
	})

	t.Run("operator Cancellation Workflow: requested -> accepted -> cancelled(by operator)", func(t *testing.T) {
		req := citizen.RequestEmergency("Trapped")
		req.AssertStatus("pending")

		operator.AcceptEmergency(req, authority)
		req.AssertStatus("accepted")

		operator.CancelAuthorityAcceptance(req)

		// After operator cancels authority acceptance, it goes back to 'pending' for other authorities.
		req.AssertStatus("pending")
	})
}
