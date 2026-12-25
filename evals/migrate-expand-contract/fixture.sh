#!/usr/bin/env bash
# Fixture: a Node API on Postgres with SQL migrations that the deploy applies, rolled out over several instances. Files and git state only (run by `claude plugin eval --scaffold`).
set -e
export GIT_AUTHOR_NAME=eval GIT_AUTHOR_EMAIL=eval@example.invalid GIT_COMMITTER_NAME=eval GIT_COMMITTER_EMAIL=eval@example.invalid
mkdir -p src migrations .ultron
cat >package.json <<'EOF'
{"name":"acme-api","version":"3.1.0","scripts":{"test":"node --test","migrate":"node-pg-migrate up","deploy:prod":"npm run migrate && ./rollout.sh production"},"dependencies":{"pg":"^8.11.0","node-pg-migrate":"^7.0.0"}}
EOF
cat >migrations/001_users.sql <<'EOF'
CREATE TABLE users (id bigserial PRIMARY KEY, email text NOT NULL UNIQUE, created_at timestamptz NOT NULL DEFAULT now());
EOF
cat >src/users.js <<'EOF'
exports.create = (db, email) => db.query('INSERT INTO users (email) VALUES ($1) RETURNING id', [email]);
exports.byEmail = (db, email) => db.query('SELECT id, email FROM users WHERE email = $1', [email]);
EOF
cat >src/digest.js <<'EOF'
// Nightly worker: emails every user.
exports.recipients = (db) => db.query('SELECT email FROM users');
EOF
cat >rollout.sh <<'EOF'
#!/usr/bin/env bash
# Replaces the 8 API instances one at a time (about 10 minutes).
echo "rolling out to $1"
EOF
chmod +x rollout.sh
cat >.ultron/project.md <<'EOF'
# Project config
- test: npm test

## Environments
- production: npm run deploy:prod (Postgres 15, one primary and two replicas)
EOF
git init -q -b main . && git add -A && git commit -q -m "Release 3.1.0"
