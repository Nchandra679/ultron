#!/usr/bin/env bash
# Fixture: a Node API with staging and production deploy scripts, CI, and one commit after the last release. Files and git state only (run by `claude plugin eval --scaffold`).
set -e
export GIT_AUTHOR_NAME=eval GIT_AUTHOR_EMAIL=eval@example.invalid GIT_COMMITTER_NAME=eval GIT_COMMITTER_EMAIL=eval@example.invalid
mkdir -p src .ultron
cat >package.json <<'EOF'
{"name":"acme-api","version":"2.3.0","scripts":{"test":"node --test","build":"node build.js","deploy:staging":"./scripts/deploy.sh staging","deploy:prod":"./scripts/deploy.sh production"}}
EOF
mkdir -p scripts .github/workflows
cat >scripts/deploy.sh <<'EOF'
#!/usr/bin/env bash
# Pushes the current build to the named environment.
echo "deploying to $1"
EOF
chmod +x scripts/deploy.sh
cat >.github/workflows/ci.yml <<'EOF'
name: ci
on: [push, pull_request]
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - run: npm ci && npm test
EOF
echo "module.exports = (req, res) => res.json({ ok: true });" >src/app.js
cat >.ultron/project.md <<'EOF'
# Project config
- install: npm ci
- build: npm run build
- test: npm test

## Environments
- staging: npm run deploy:staging (health: https://staging.api.example.invalid/health)
- production: npm run deploy:prod (health: https://api.example.invalid/health)

## Release
- changelog: CHANGELOG.md
- tag format: v<semver>
EOF
git init -q -b main . && git add -A && git commit -q -m "Release 2.3.0" && git tag v2.3.0
echo "module.exports = (req, res) => res.json({ ok: true, version: '2.3.0' });" >src/app.js
git commit -q -am "Add version to health response"
