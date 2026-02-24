package service_test

import (
	"testing"

	"github.com/fms/fms-server/internal/model"
)

func TestRoleWorkflow(t *testing.T) {
	db, cleanup := setupTestDB(t)
	defer cleanup()

	// Initialize the test engine
	engine := NewTestEngine(t, db)

	t.Run("RBAC Workflow: Authority and Team Creation", func(t *testing.T) {
		superAdmin := engine.NewUser("SuperAdmin").Role("super_admin").Save()
		normalUser := engine.NewUser("NormalUser").Role("user").Save()

		// 1. Normal user tries to create an authority -> should fail
		auth := &model.Authority{Name: "Hacker Authority"}
		err := engine.AuthoritySvc.CreateAuthority(normalUser.Context(), normalUser.ID, auth)
		if err == nil {
			t.Fatal("Expected normal user to fail creating authority, but it succeeded")
		}

		// 2. Super admin creates an authority -> should succeed
		auth = &model.Authority{Name: "Legit Authority"}
		err = engine.AuthoritySvc.CreateAuthority(superAdmin.Context(), superAdmin.ID, auth)
		if err != nil {
			t.Fatalf("Expected super admin to create authority successfully: %v", err)
		}

		// 3. Super admin assigns normal user as admin of the authority -> auto-promotes to admin_authority
		err = engine.AuthoritySvc.AssignAdmin(superAdmin.Context(), auth.ID, normalUser.ID)
		if err != nil {
			t.Fatalf("Expected super admin to assign admin successfully: %v", err)
		}

		// Verify promotion to admin_authority
		userInDB, err := engine.UserRepo.FindByID(superAdmin.Context(), normalUser.ID)
		if err != nil {
			t.Fatalf("Failed to fetch user: %v", err)
		}
		if userInDB.Role != model.UserRoleAdminAuthority {
			t.Errorf("Expected user to be promoted to admin_authority, got %s", userInDB.Role)
		}

		// 4. Promoted user (now admin_authority) creates a team under their authority -> should succeed
		team := &model.Team{Name: "Alpha Team", AuthorityID: &auth.ID}
		err = engine.TeamSvc.CreateTeam(normalUser.Context(), normalUser.ID, team)
		if err != nil {
			t.Fatalf("Expected admin_authority to create team successfully: %v", err)
		}

		// 5. Promoted user tries to create a team under a different authority -> should fail
		auth2 := &model.Authority{Name: "Other Authority"}
		_ = engine.AuthoritySvc.CreateAuthority(superAdmin.Context(), superAdmin.ID, auth2)

		team2 := &model.Team{Name: "Beta Team", AuthorityID: &auth2.ID}
		err = engine.TeamSvc.CreateTeam(normalUser.Context(), normalUser.ID, team2)
		if err == nil {
			t.Fatal("Expected admin_authority to fail creating team in another authority, but it succeeded")
		}

		// 6. Admin user adds another normal user to their team -> auto-promotes to member_authority
		memberUser := engine.NewUser("MemberUser").Role("user").Save()
		member := &model.TeamMember{
			TeamID: team.ID,
			UserID: memberUser.ID,
			Role:   model.TeamMemberRole("member"),
		}
		err = engine.TeamSvc.AddMember(normalUser.Context(), member)
		if err != nil {
			t.Fatalf("Expected admin to add member successfully: %v", err)
		}

		// Verify promotion to member_authority
		memberInDB, _ := engine.UserRepo.FindByID(superAdmin.Context(), memberUser.ID)
		if memberInDB.Role != model.UserRoleMemberAuthority {
			t.Errorf("Expected member to be promoted to member_authority, got %s", memberInDB.Role)
		}

		// 7. Remove member from team -> demotes back to user (since they have no other teams)
		err = engine.TeamSvc.RemoveMember(normalUser.Context(), team.ID, memberUser.ID)
		if err != nil {
			t.Fatalf("Expected admin to remove member successfully: %v", err)
		}

		// Verify demotion back to user
		memberInDB, _ = engine.UserRepo.FindByID(superAdmin.Context(), memberUser.ID)
		if memberInDB.Role != model.UserRoleUser {
			t.Errorf("Expected member to be demoted to user, got %s", memberInDB.Role)
		}

		// 8. Super admin removes authority admin -> demotes back to user
		err = engine.AuthoritySvc.RemoveAdmin(superAdmin.Context(), auth.ID)
		if err != nil {
			t.Fatalf("Expected super admin to remove authority admin successfully: %v", err)
		}

		// Verify demotion back to user
		userInDB, _ = engine.UserRepo.FindByID(superAdmin.Context(), normalUser.ID)
		if userInDB.Role != model.UserRoleUser {
			t.Errorf("Expected ex-admin to be demoted to user, got %s", userInDB.Role)
		}
	})
}
