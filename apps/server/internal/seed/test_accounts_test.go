package seed

import (
	"testing"

	"github.com/fms/fms-server/internal/model"
)

func TestDefaultTestAccounts(t *testing.T) {
	accounts := DefaultTestAccounts("example.test")
	if len(accounts) != 5 {
		t.Fatalf("expected 5 accounts, got %d", len(accounts))
	}

	seen := make(map[string]bool, len(accounts))
	for _, account := range accounts {
		if account.Password != account.Email {
			t.Fatalf("expected password to match email for %s", account.Key)
		}
		if seen[account.Email] {
			t.Fatalf("duplicate email found: %s", account.Email)
		}
		seen[account.Email] = true
	}

	if accounts[0].Role != model.UserRoleAdmin {
		t.Fatalf("expected first account to be admin, got %s", accounts[0].Role)
	}
	if accounts[2].TeamRole == nil || *accounts[2].TeamRole != model.TeamMemberRoleLead {
		t.Fatalf("expected lead team role for %s", accounts[2].Key)
	}
	if accounts[3].TeamRole == nil || *accounts[3].TeamRole != model.TeamMemberRoleMember {
		t.Fatalf("expected member team role for %s", accounts[3].Key)
	}
}

func TestDefaultTestAccountsUsesFallbackDomain(t *testing.T) {
	accounts := DefaultTestAccounts("")
	if accounts[0].Email != "qa+admin@"+defaultTestAccountDomain {
		t.Fatalf("unexpected fallback email: %s", accounts[0].Email)
	}
}
