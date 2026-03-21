package seed

import (
	"context"
	"errors"
	"fmt"
	"strings"

	firebaseauth "firebase.google.com/go/v4/auth"
	"github.com/fms/fms-server/internal/client"
	"github.com/fms/fms-server/internal/model"
	"github.com/fms/fms-server/internal/repository"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

const (
	defaultTestAccountDomain = "fms-qa.local"
	testAuthorityName        = "FMS QA Authority"
	testTeamName             = "FMS QA Response Team"
	testAuthorityLatitude    = 14.5995
	testAuthorityLongitude   = 120.9842
	testAuthorityRadiusKm    = 50.0
)

type TestAccount struct {
	Key          string
	DisplayName  string
	Email        string
	LegacyEmails []string
	Password     string
	Role         model.UserRole
	TeamRole     *model.TeamMemberRole
}

type SeededTestAccount struct {
	TestAccount
	FirebaseUID string
	UserID      string
}

type SeedSummary struct {
	AuthorityID string
	TeamID      string
	Accounts    []SeededTestAccount
}

type TestAccountSeeder struct {
	db       *pgxpool.Pool
	userRepo *repository.UserRepository
	auth     *client.AuthClient
}

func NewTestAccountSeeder(db *pgxpool.Pool, authClient *client.AuthClient) *TestAccountSeeder {
	return &TestAccountSeeder{
		db:       db,
		userRepo: repository.NewUserRepository(db),
		auth:     authClient,
	}
}

func DefaultTestAccounts(domain string) []TestAccount {
	domain = strings.TrimSpace(domain)
	if domain == "" {
		domain = defaultTestAccountDomain
	}

	leadRole := model.TeamMemberRoleLead
	memberRole := model.TeamMemberRoleMember

	accounts := []TestAccount{
		{
			Key:          "admin",
			DisplayName:  "QA Admin",
			Email:        fmt.Sprintf("qa+admin@%s", domain),
			LegacyEmails: []string{fmt.Sprintf("qa+super_admin@%s", domain)},
			Role:         model.UserRoleAdmin,
		},
		{
			Key:         "responder_admin",
			DisplayName: "QA Responder Admin",
			Email:       fmt.Sprintf("qa+responder_admin@%s", domain),
			LegacyEmails: []string{
				fmt.Sprintf("qa+authority_admin@%s", domain),
				fmt.Sprintf("qa+admin_authority@%s", domain),
			},
			Role: model.UserRoleResponderAdmin,
		},
		{
			Key:          "responder_lead",
			DisplayName:  "QA Team Lead",
			Email:        fmt.Sprintf("qa+responder.lead@%s", domain),
			LegacyEmails: []string{fmt.Sprintf("qa+member_authority.lead@%s", domain)},
			Role:         model.UserRoleResponder,
			TeamRole:     &leadRole,
		},
		{
			Key:          "responder_member",
			DisplayName:  "QA Team Member",
			Email:        fmt.Sprintf("qa+responder.member@%s", domain),
			LegacyEmails: []string{fmt.Sprintf("qa+member_authority.member@%s", domain)},
			Role:         model.UserRoleResponder,
			TeamRole:     &memberRole,
		},
		{
			Key:         "user",
			DisplayName: "QA Normal User",
			Email:       fmt.Sprintf("qa+user@%s", domain),
			Role:        model.UserRoleUser,
		},
	}

	for i := range accounts {
		// Deterministic credentials simplify local QA automation; this data is only
		// intended for non-production seeded environments.
		accounts[i].Password = accounts[i].Email
	}

	return accounts
}

func (s *TestAccountSeeder) Seed(ctx context.Context, domain string) (*SeedSummary, error) {
	accounts := DefaultTestAccounts(domain)
	seeded := make([]SeededTestAccount, 0, len(accounts))
	byKey := make(map[string]SeededTestAccount, len(accounts))

	for _, account := range accounts {
		firebaseUser, err := s.upsertFirebaseUser(ctx, account)
		if err != nil {
			return nil, fmt.Errorf("seed firebase account %s: %w", account.Key, err)
		}

		databaseUser, err := s.upsertDatabaseUser(ctx, account, firebaseUser.UID)
		if err != nil {
			return nil, fmt.Errorf("seed database account %s: %w", account.Key, err)
		}

		seededAccount := SeededTestAccount{
			TestAccount: account,
			FirebaseUID: firebaseUser.UID,
			UserID:      databaseUser.ID,
		}
		seeded = append(seeded, seededAccount)
		byKey[account.Key] = seededAccount
	}

	authorityID, err := s.upsertAuthority(ctx, byKey["responder_admin"].UserID, byKey["responder_admin"].Email)
	if err != nil {
		return nil, fmt.Errorf("seed authority: %w", err)
	}

	teamID, err := s.upsertTeam(ctx, authorityID, byKey["responder_lead"].Email)
	if err != nil {
		return nil, fmt.Errorf("seed team: %w", err)
	}

	if err := s.upsertTeamMember(ctx, teamID, byKey["responder_lead"].UserID, model.TeamMemberRoleLead); err != nil {
		return nil, fmt.Errorf("seed lead team member: %w", err)
	}
	if err := s.upsertTeamMember(ctx, teamID, byKey["responder_member"].UserID, model.TeamMemberRoleMember); err != nil {
		return nil, fmt.Errorf("seed member team member: %w", err)
	}

	for _, account := range seeded {
		claims := map[string]interface{}{
			"role":         account.Role,
			"test_account": true,
		}

		switch account.Key {
		case "responder_admin":
			claims["authority_id"] = authorityID
		case "responder_lead", "responder_member":
			claims["authority_id"] = authorityID
			claims["team_id"] = teamID
			if account.TeamRole != nil {
				claims["team_role"] = *account.TeamRole
			}
		}

		if err := s.auth.SetCustomUserClaims(ctx, account.FirebaseUID, claims); err != nil {
			// Claims must mirror DB assignments or auth middleware can authorize a
			// different scope than relational data expects.
			return nil, fmt.Errorf("sync custom claims for %s: %w", account.Key, err)
		}
	}

	return &SeedSummary{
		AuthorityID: authorityID,
		TeamID:      teamID,
		Accounts:    seeded,
	}, nil
}

func (s *TestAccountSeeder) upsertFirebaseUser(ctx context.Context, account TestAccount) (*firebaseauth.UserRecord, error) {
	// Search both current and historical emails to keep seed reruns idempotent
	// after naming convention changes.
	user, err := s.findFirebaseUserByEmails(ctx, append([]string{account.Email}, account.LegacyEmails...))
	if err != nil {
		return nil, err
	}

	if user == nil {
		createReq := (&firebaseauth.UserToCreate{}).
			Email(account.Email).
			Password(account.Password).
			DisplayName(account.DisplayName).
			EmailVerified(true).
			Disabled(false)

		return s.auth.CreateUser(ctx, createReq)
	}

	updateReq := (&firebaseauth.UserToUpdate{}).
		Email(account.Email).
		Password(account.Password).
		DisplayName(account.DisplayName).
		EmailVerified(true).
		Disabled(false)

	return s.auth.UpdateUser(ctx, user.UID, updateReq)
}

func (s *TestAccountSeeder) upsertDatabaseUser(ctx context.Context, account TestAccount, firebaseUID string) (*model.User, error) {
	user, err := s.userRepo.FindByFirebaseUID(ctx, firebaseUID)
	if err != nil {
		if !errors.Is(err, pgx.ErrNoRows) {
			return nil, err
		}

		// Fall back to legacy emails so we re-link migrated QA users instead of
		// creating duplicate rows.
		user, err = s.findDatabaseUserByEmails(ctx, append([]string{account.Email}, account.LegacyEmails...))
		if err != nil {
			return nil, err
		}
	}

	if user == nil {
		user = &model.User{
			FirebaseUID: firebaseUID,
			Email:       account.Email,
			DisplayName: account.DisplayName,
			Role:        account.Role,
			Verified:    true,
			Provider:    "password",
		}
		if err := s.userRepo.Create(ctx, user); err != nil {
			return nil, err
		}
		return user, nil
	}

	user.FirebaseUID = firebaseUID
	user.Email = account.Email
	user.DisplayName = account.DisplayName
	user.Role = account.Role
	user.Verified = true
	user.Provider = "password"
	user.IsActive = true
	user.PasswordHash = ""

	if err := s.userRepo.Update(ctx, user); err != nil {
		return nil, err
	}

	return user, nil
}

func (s *TestAccountSeeder) findFirebaseUserByEmails(ctx context.Context, emails []string) (*firebaseauth.UserRecord, error) {
	for _, email := range emails {
		if strings.TrimSpace(email) == "" {
			continue
		}

		user, err := s.auth.GetUserByEmail(ctx, email)
		if err == nil {
			return user, nil
		}
		if firebaseauth.IsUserNotFound(err) || firebaseauth.IsEmailNotFound(err) {
			continue
		}
		return nil, err
	}

	return nil, nil
}

func (s *TestAccountSeeder) findDatabaseUserByEmails(ctx context.Context, emails []string) (*model.User, error) {
	for _, email := range emails {
		if strings.TrimSpace(email) == "" {
			continue
		}

		user, err := s.userRepo.FindByEmail(ctx, email)
		if err == nil {
			return user, nil
		}
		if errors.Is(err, pgx.ErrNoRows) {
			continue
		}
		return nil, err
	}

	return nil, nil
}

func (s *TestAccountSeeder) upsertAuthority(ctx context.Context, adminUserID, adminEmail string) (string, error) {
	var authorityID string
	err := s.db.QueryRow(ctx, `SELECT id FROM authorities WHERE name = $1 LIMIT 1`, testAuthorityName).Scan(&authorityID)
	if err != nil {
		if !errors.Is(err, pgx.ErrNoRows) {
			return "", err
		}

		err = s.db.QueryRow(ctx, `
			INSERT INTO authorities (
				name, description, admin_user_id, center_latitude, center_longitude,
				response_radius_km, contact_email, is_active
			)
			VALUES ($1, $2, $3, $4, $5, $6, $7, TRUE)
			RETURNING id
		`,
			testAuthorityName,
			"Seeded authority for QA role-based access testing.",
			adminUserID,
			testAuthorityLatitude,
			testAuthorityLongitude,
			testAuthorityRadiusKm,
			adminEmail,
		).Scan(&authorityID)
		if err != nil {
			return "", err
		}

		return authorityID, nil
	}

	_, err = s.db.Exec(ctx, `
		UPDATE authorities
		SET description = $2,
		    admin_user_id = $3,
		    center_latitude = $4,
		    center_longitude = $5,
		    response_radius_km = $6,
		    contact_email = $7,
		    is_active = TRUE,
		    updated_at = NOW()
		WHERE id = $1
	`, authorityID,
		"Seeded authority for QA role-based access testing.",
		adminUserID,
		testAuthorityLatitude,
		testAuthorityLongitude,
		testAuthorityRadiusKm,
		adminEmail,
	)
	if err != nil {
		return "", err
	}

	return authorityID, nil
}

func (s *TestAccountSeeder) upsertTeam(ctx context.Context, authorityID, contactEmail string) (string, error) {
	var teamID string
	err := s.db.QueryRow(ctx, `SELECT id FROM teams WHERE authority_id = $1 AND name = $2 LIMIT 1`, authorityID, testTeamName).Scan(&teamID)
	if err != nil {
		if !errors.Is(err, pgx.ErrNoRows) {
			return "", err
		}

		err = s.db.QueryRow(ctx, `
			INSERT INTO teams (authority_id, name, description, contact_email, is_active)
			VALUES ($1, $2, $3, $4, TRUE)
			RETURNING id
		`,
			authorityID,
			testTeamName,
			"Seeded response team for QA role-based access testing.",
			contactEmail,
		).Scan(&teamID)
		if err != nil {
			return "", err
		}

		return teamID, nil
	}

	_, err = s.db.Exec(ctx, `
		UPDATE teams
		SET authority_id = $2,
		    description = $3,
		    contact_email = $4,
		    is_active = TRUE,
		    updated_at = NOW()
		WHERE id = $1
	`, teamID,
		authorityID,
		"Seeded response team for QA role-based access testing.",
		contactEmail,
	)
	if err != nil {
		return "", err
	}

	return teamID, nil
}

func (s *TestAccountSeeder) upsertTeamMember(ctx context.Context, teamID, userID string, role model.TeamMemberRole) error {
	_, err := s.db.Exec(ctx, `
		INSERT INTO team_members (team_id, user_id, role, is_active)
		VALUES ($1, $2, $3, TRUE)
		ON CONFLICT (team_id, user_id)
		DO UPDATE SET role = EXCLUDED.role, is_active = TRUE
	`, teamID, userID, role)
	return err
}
