package service_test

import (
	"context"
	"fmt"
	"testing"
	"time"

	"github.com/fms/fms-server/internal/middleware"
	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/repository"
	"github.com/fms/fms-server/internal/service"
	"github.com/jackc/pgx/v5/pgxpool"
)

// ---------------------------------------------------------------------------
// TrackingChannel — test-only NotificationChannel
//
// Uses model.NotificationChannelWeb ('web') so DB CHECK constraints pass.
// Always reports itself as available (no token or email required).
// Records every user it was asked to notify so tests can assert delivery.
// ---------------------------------------------------------------------------

type TrackingChannel struct {
	// SentTo holds the IDs of every user that was successfully "sent" to.
	SentTo []string
}

func (c *TrackingChannel) Type() model.NotificationChannel {
	return model.NotificationChannelWeb
}

func (c *TrackingChannel) IsAvailableFor(_ *model.User) bool {
	return true // always reachable in tests
}

func (c *TrackingChannel) Send(_ context.Context, user *model.User, _ *model.Alert) error {
	c.SentTo = append(c.SentTo, user.ID)
	return nil
}

func (c *TrackingChannel) SendBatch(_ context.Context, users []*model.User, _ *model.Alert) map[string]error {
	results := make(map[string]error, len(users))
	for _, u := range users {
		c.SentTo = append(c.SentTo, u.ID)
		results[u.ID] = nil
	}
	return results
}

// WasNotified reports whether the given user ID appears in the sent list.
func (c *TrackingChannel) WasNotified(userID string) bool {
	for _, id := range c.SentTo {
		if id == userID {
			return true
		}
	}
	return false
}

// Reset clears the tracking state between test cases.
func (c *TrackingChannel) Reset() {
	c.SentTo = c.SentTo[:0]
}

// TestEngine provides a fluent, highly readable API to create test data and execute workflows.
type TestEngine struct {
	t               *testing.T
	db              *pgxpool.Pool
	ctx             context.Context
	UserSvc         *service.UserService
	AuthoritySvc    *service.AuthorityService
	TeamSvc         *service.TeamService
	EmergencySvc    *service.EmergencyService
	AlertSvc        *service.AlertService
	NotificationSvc *service.NotificationService
	EmergencyRepo   *repository.EmergencyRepository
	UserRepo        *repository.UserRepository
	// TrackingChannel captures every in-process notification delivery attempt.
	// Tests can call TrackingChannel.WasNotified(userID) to assert dispatch.
	TrackingChannel *TrackingChannel
}

func NewTestEngine(t *testing.T, db *pgxpool.Pool) *TestEngine {
	ctx := context.Background()

	userRepo := repository.NewUserRepository(db)
	emergencyRepo := repository.NewEmergencyRepository(db)
	teamRepo := repository.NewTeamRepository(db)
	authRepo := repository.NewAuthorityRepository(db)
	deviceRepo := repository.NewDeviceRepository(db)
	alertRepo := repository.NewAlertRepository(db)
	notificationRepo := repository.NewNotificationRepository(db)

	userSvc := service.NewUserService(userRepo)
	authoritySvc := service.NewAuthorityService(authRepo, userRepo, teamRepo)
	teamSvc := service.NewTeamService(teamRepo, userRepo, authRepo, db)

	// Register the TrackingChannel so that notification delivery is observable in tests.
	// It uses channel type 'web' which satisfies the DB CHECK constraint.
	tracker := &TrackingChannel{}
	channelRegistry := service.NewChannelRegistry()
	channelRegistry.Register(tracker)

	notificationSvc := service.NewNotificationService(userSvc, notificationRepo, channelRegistry)
	alertDispatcher := service.NewAlertDispatcher(notificationSvc)
	alertSvc := service.NewAlertService(deviceRepo, alertRepo, alertDispatcher)

	// Pass nil for Firebase DB client since we are primarily integration testing the state machine in Postgres.
	emergencySvc := service.NewEmergencyService(nil, emergencyRepo, teamRepo, authRepo, alertSvc, notificationSvc)

	return &TestEngine{
		t:               t,
		db:              db,
		ctx:             ctx,
		UserSvc:         userSvc,
		AuthoritySvc:    authoritySvc,
		TeamSvc:         teamSvc,
		EmergencySvc:    emergencySvc,
		AlertSvc:        alertSvc,
		NotificationSvc: notificationSvc,
		EmergencyRepo:   emergencyRepo,
		UserRepo:        userRepo,
		TrackingChannel: tracker,
	}
}

// ---------------------------------------------------------------------------
// Notification assertion helpers
// ---------------------------------------------------------------------------

// NotificationCountForUser returns the number of notification rows in the DB for userID.
// This verifies that CreateNotification succeeded, independent of channel delivery.
func (e *TestEngine) NotificationCountForUser(userID string) int {
	var count int
	err := e.db.QueryRow(e.ctx,
		`SELECT COUNT(*) FROM notifications WHERE user_id = $1`, userID,
	).Scan(&count)
	if err != nil {
		e.t.Fatalf("NotificationCountForUser(%s): query failed: %v", userID, err)
	}
	return count
}

// AssertUserNotified fails the test if no notification record exists for userID in the DB
// AND the TrackingChannel did not record a delivery attempt. Both layers are checked so
// the assertion catches failures in either the persistence path or the send path.
func (e *TestEngine) AssertUserNotified(userID, reason string) {
	e.t.Helper()

	dbCount := e.NotificationCountForUser(userID)
	channelDelivered := e.TrackingChannel.WasNotified(userID)

	if dbCount == 0 {
		e.t.Errorf("AssertUserNotified(%s) [%s]: expected ≥1 notification record in DB, got 0", userID, reason)
	}
	if !channelDelivered {
		e.t.Errorf("AssertUserNotified(%s) [%s]: TrackingChannel never received a Send() call for this user", userID, reason)
	}
}

// --- User Builder ---

type TestUserBuilder struct {
	engine *TestEngine
	name   string
	role   string
}

func (e *TestEngine) NewUser(name string) *TestUserBuilder {
	return &TestUserBuilder{
		engine: e,
		name:   name,
		role:   "user", // Default role
	}
}

func (b *TestUserBuilder) Role(r string) *TestUserBuilder {
	b.role = r
	return b
}

func (b *TestUserBuilder) Save() *TestUser {
	var id string
	uniqueSuffix := fmt.Sprintf("%d", time.Now().UnixNano())
	uid := "fb_" + b.name + "_" + uniqueSuffix
	email := b.name + "_" + uniqueSuffix + "@test.com"

	err := b.engine.db.QueryRow(b.engine.ctx, `
		INSERT INTO users (firebase_uid, email, display_name, role, is_active, verified, password_hash)
		VALUES ($1, $2, $3, $4, true, true, '') RETURNING id
	`, uid, email, b.name, b.role).Scan(&id)

	if err != nil {
		b.engine.t.Fatalf("Failed to create test user %s: %v", b.name, err)
	}

	return &TestUser{
		engine:      b.engine,
		ID:          id,
		FirebaseUID: uid,
		Role:        b.role,
		Name:        b.name,
	}
}

// --- Authority Builder ---
type TestAuthorityBuilder struct {
	engine *TestEngine
	name   string
	admin  *TestUser
}

func (e *TestEngine) NewAuthority(name string) *TestAuthorityBuilder {
	return &TestAuthorityBuilder{
		engine: e,
		name:   name,
	}
}

func (b *TestAuthorityBuilder) WithAdmin(admin *TestUser) *TestAuthorityBuilder {
	b.admin = admin
	return b
}

func (b *TestAuthorityBuilder) Save() *TestAuthority {
	var id string
	err := b.engine.db.QueryRow(b.engine.ctx, `
		INSERT INTO authorities (name) VALUES ($1) RETURNING id
	`, b.name).Scan(&id)

	if err != nil {
		b.engine.t.Fatalf("Failed to create authority %s: %v", b.name, err)
	}

	_, err = b.engine.db.Exec(b.engine.ctx, `
		UPDATE authorities SET admin_user_id = $2 WHERE id = $1
	`, id, b.admin.ID)

	if err != nil {
		b.engine.t.Fatalf("Failed to add admin %s (%s) to authority %s (%s): %v", b.admin.Name, b.admin.ID, b.name, id, err)
	}

	return &TestAuthority{
		ID:    id,
		Name:  b.name,
		Admin: b.admin,
	}
}

// --- Test Entities ---

type TestUser struct {
	engine      *TestEngine
	ID          string
	FirebaseUID string
	Role        string
	Name        string
}

type TestAuthority struct {
	ID    string
	Name  string
	Admin *TestUser
}

type TestTeam struct {
	ID   string
	Name string
}

type TestEmergency struct {
	engine *TestEngine
	ID     string
}

// --- Context Setup ---

func (u *TestUser) Context() context.Context {
	user := &model.User{
		ID:          u.ID,
		FirebaseUID: u.FirebaseUID,
		Role:        model.UserRole(u.Role),
		DisplayName: u.Name,
	}
	return middleware.ContextWithUser(u.engine.ctx, user)
}

// --- Setup Actions ---

func (u *TestUser) CreateAuthority(name string) *TestAuthority {
	auth := &model.Authority{
		Name:        name,
		AdminUserID: &u.ID,
	}
	err := u.engine.AuthoritySvc.CreateAuthority(u.Context(), u.ID, auth)
	if err != nil {
		u.engine.t.Fatalf("Failed to create authority %s: %v", name, err)
	}
	return &TestAuthority{ID: auth.ID, Name: name, Admin: u}
}

func (u *TestUser) CreateTeam(auth *TestAuthority, name string) *TestTeam {
	team := &model.Team{
		AuthorityID: &auth.ID,
		Name:        name,
	}
	err := u.engine.TeamSvc.CreateTeam(u.Context(), u.ID, team)
	if err != nil {
		u.engine.t.Fatalf("Failed to create team %s: %v", name, err)
	}
	return &TestTeam{ID: team.ID, Name: name}
}

func (u *TestUser) AssignUserToTeam(team *TestTeam, target *TestUser, role string) {
	member := &model.TeamMember{
		TeamID: team.ID,
		UserID: target.ID,
		Role:   model.TeamMemberRole(role),
	}
	err := u.engine.TeamSvc.AddMember(u.Context(), member)
	if err != nil {
		u.engine.t.Fatalf("Failed to assign %s to %s: %v", target.Name, team.Name, err)
	}
}

// --- Emergency Workflow Actions ---

func (u *TestUser) RequestEmergency(msg string) *TestEmergency {
	emergency := &model.Emergency{
		RequesterID:    u.FirebaseUID,
		Status:         model.EmergencyStatusPending,
		EmergencyType:  model.EmergencyTypeOthers,
		Priority:       model.EmergencyPriorityHigh,
		NumberOfPeople: 1,
		Location:       &model.Location{Latitude: 10.0, Longitude: 100.0},
		Message:        msg,
	}
	_, err := u.engine.EmergencySvc.CreateEmergency(u.Context(), emergency)
	if err != nil {
		u.engine.t.Fatalf("%s failed to request emergency: %v", u.Name, err)
	}
	return &TestEmergency{engine: u.engine, ID: emergency.ID}
}

func (u *TestUser) CancelEmergencyRequest(req *TestEmergency) {
	err := u.engine.EmergencySvc.CancelEmergency(u.Context(), u.FirebaseUID)
	if err != nil {
		u.engine.t.Fatalf("%s failed to cancel emergency: %v", u.Name, err)
	}
}

func (u *TestUser) AcceptEmergency(req *TestEmergency, auth *TestAuthority) {
	err := u.engine.EmergencySvc.AcceptEmergencyForAuthority(u.Context(), req.ID, u.ID, auth.ID)
	if err != nil {
		u.engine.t.Fatalf("%s failed to accept emergency for authority: %v", u.Name, err)
	}
}

func (u *TestUser) CancelAuthorityAcceptance(req *TestEmergency) {
	err := u.engine.EmergencySvc.CancelAuthorityAcceptance(u.Context(), req.ID, u.ID)
	if err != nil {
		u.engine.t.Fatalf("%s failed to cancel authority acceptance: %v", u.Name, err)
	}
}

func (u *TestUser) AssignToTeam(req *TestEmergency, team *TestTeam) {
	err := u.engine.EmergencySvc.AssignEmergencyToTeam(u.Context(), req.ID, team.ID, u.ID)
	if err != nil {
		u.engine.t.Fatalf("%s failed to assign team to emergency: %v", u.Name, err)
	}
}

func (u *TestUser) AcceptTeamAssignment(req *TestEmergency) {
	err := u.engine.EmergencySvc.AcceptByTeam(u.Context(), req.ID, u.ID)
	if err != nil {
		u.engine.t.Fatalf("%s failed to accept team assignment: %v", u.Name, err)
	}
}

func (u *TestUser) RejectTeamAssignment(req *TestEmergency, reason string) {
	err := u.engine.EmergencySvc.RejectByTeam(u.Context(), req.ID, u.ID, reason)
	if err != nil {
		u.engine.t.Fatalf("%s failed to reject team assignment: %v", u.Name, err)
	}
}

func (u *TestUser) ArriveOnScene(req *TestEmergency) {
	err := u.engine.EmergencySvc.UpdateStatus(u.Context(), req.ID, u.ID, model.EmergencyStatusOnScene)
	if err != nil {
		u.engine.t.Fatalf("%s failed to arrive on scene: %v", u.Name, err)
	}
}

func (u *TestUser) Resolve(req *TestEmergency, notes string) {
	err := u.engine.EmergencySvc.ResolveEmergency(u.Context(), req.ID, u.ID, notes)
	if err != nil {
		u.engine.t.Fatalf("%s failed to resolve emergency: %v", u.Name, err)
	}
}

func (e *TestEmergency) Status() string {
	em, err := e.engine.EmergencyRepo.FindByID(e.engine.ctx, e.ID)
	if err != nil {
		e.engine.t.Fatalf("Failed to fetch emergency %s: %v", e.ID, err)
	}
	if em == nil {
		e.engine.t.Fatalf("Emergency %s not found", e.ID)
	}
	return string(em.Status)
}

func (e *TestEmergency) AssertStatus(expected string) {
	status := e.Status()
	if status != expected {
		e.engine.t.Fatalf("Expected emergency status '%s', got '%s'", expected, status)
	}
}
