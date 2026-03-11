# QA Test Accounts

Use `make seed-test-accounts` from `apps/server` to create or refresh the role-based QA accounts in both Firebase Authentication and PostgreSQL.

The seeder keeps all accounts aligned with these rules:

- email/password provider only
- email verified in Firebase
- `verified = true` in PostgreSQL
- predictable email pattern using `qa+<role>@<domain>`
- password is identical to the email for each account
- role data synchronized into PostgreSQL and Firebase custom claims

Default email domain: `fms-qa.local`

Accounts created by the seeder:

| Access | Email | Password | Notes |
| --- | --- | --- | --- |
| `admin` | `qa+admin@fms-qa.local` | same as email | Full platform access |
| `responder_admin` | `qa+responder_admin@fms-qa.local` | same as email | Assigned to seeded QA authority |
| `responder (lead)` | `qa+responder.lead@fms-qa.local` | same as email | Added to seeded QA team as `lead` |
| `responder (member)` | `qa+responder.member@fms-qa.local` | same as email | Added to seeded QA team as `member` |
| `user` | `qa+user@fms-qa.local` | same as email | Normal verified user |

Seeded support data:

- authority: `FMS QA Authority`
- team: `FMS QA Response Team`

Optional overrides:

- `TEST_ACCOUNT_EMAIL_DOMAIN` changes the email domain
- `ALLOW_TEST_ACCOUNT_SEED_IN_PRODUCTION=true` bypasses the production safety guard

Example:

```bash
TEST_ACCOUNT_EMAIL_DOMAIN=staging.fms.local make seed-test-accounts
```
