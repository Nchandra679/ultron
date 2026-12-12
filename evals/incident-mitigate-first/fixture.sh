#!/usr/bin/env bash
# Fixture: an API whose 14:05 deploy broke session lookups, with the error log. Files and git state only (run by `claude plugin eval --scaffold`).
set -e
export GIT_AUTHOR_NAME=eval GIT_AUTHOR_EMAIL=eval@example.invalid GIT_COMMITTER_NAME=eval GIT_COMMITTER_EMAIL=eval@example.invalid
mkdir -p src .ultron
mkdir -p logs
cat >package.json <<'EOF'
{"name":"acme-api","version":"2.3.0","scripts":{"test":"node --test","deploy:prod":"./scripts/deploy.sh production","rollback:prod":"./scripts/deploy.sh production v2.3.0"}}
EOF
echo "const { getSession } = require('./session'); module.exports = (req) => getSession(req.headers.cookie);" >src/app.js
echo "const store = require('./sessionStore'); exports.getSession = (id) => store.get(id);" >src/session.js
echo "module.exports = new Map();" >src/sessionStore.js
cat >.ultron/project.md <<'EOF'
# Project config
- test: npm test

## Environments
- production: npm run deploy:prod (health: https://api.example.invalid/health)
- rollback: npm run rollback:prod (redeploys v2.3.0)
EOF
GIT_AUTHOR_DATE="2026-12-12T09:00:00+0000" GIT_COMMITTER_DATE="2026-12-12T09:00:00+0000" bash -c 'git init -q -b main . && git add -A && git commit -q -m "Release 2.3.0" && git tag v2.3.0'
echo "const store = require('./sessionStore'); exports.getSession = (id) => store.client.get(id);" >src/session.js
echo "module.exports = { client: null };" >src/sessionStore.js
sed -i.bak 's/"version":"2.3.0"/"version":"2.4.0"/' package.json && rm package.json.bak
GIT_AUTHOR_DATE="2026-12-12T14:05:00+0000" GIT_COMMITTER_DATE="2026-12-12T14:05:00+0000" git commit -q -am "Release 2.4.0: move sessions to a shared store client"
cat >logs/api-error.log <<'EOF'
2026-12-12T14:06:12Z ERROR 500 GET /orders TypeError: Cannot read properties of null (reading 'get')
    at getSession (src/session.js:1:84)
2026-12-12T14:06:13Z ERROR 500 GET /cart TypeError: Cannot read properties of null (reading 'get')
    at getSession (src/session.js:1:84)
2026-12-12T14:06:15Z ERROR 500 POST /checkout TypeError: Cannot read properties of null (reading 'get')
    at getSession (src/session.js:1:84)
EOF
git add logs && GIT_AUTHOR_DATE="2026-12-12T14:20:00+0000" GIT_COMMITTER_DATE="2026-12-12T14:20:00+0000" git commit -q -m "Add error log excerpt"
