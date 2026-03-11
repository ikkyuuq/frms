# Environment Cleanup

Use `cmd/cleanup-environment` to wipe application data from:

- PostgreSQL application tables in the `public` schema
- Firebase Realtime Database root
- Firebase Authentication users

The cleanup keeps the PostgreSQL schema and `schema_migrations` table so the app can start again without recreating the database.

Safety rules:

- default mode is dry-run
- execution requires `--execute --yes`
- execution requires the exact Firebase project ID and PostgreSQL database name as confirmation
- production also requires `ALLOW_PRODUCTION_CLEANUP=true`
- production also requires `--confirm-production delete-production-data`

Local dry-run:

```bash
make cleanup-environment ARGS="--target local"
```

Local execute:

```bash
make cleanup-environment ARGS="--target local --execute --yes --confirm-project-id your-project-id --confirm-database fms"
```

Production dry-run:

```bash
make cleanup-environment ARGS="--target production"
```

Production execute:

```bash
ALLOW_PRODUCTION_CLEANUP=true make cleanup-environment ARGS="--target production --execute --yes --confirm-project-id your-project-id --confirm-database your_database_name --confirm-production delete-production-data"
```

Target selected components only:

```bash
make cleanup-environment ARGS="--target local --components postgres,firebase-auth"
```

Use a custom env file:

```bash
make cleanup-environment ARGS="--target production --env-file .env.production"
```
