#!/usr/bin/env bash
# Fixture: an Express API with Redis and an auth middleware, no rate limiting yet. Files and git state only (run by `claude plugin eval --scaffold`).
set -e
export GIT_AUTHOR_NAME=eval GIT_AUTHOR_EMAIL=eval@example.invalid GIT_COMMITTER_NAME=eval GIT_COMMITTER_EMAIL=eval@example.invalid
mkdir -p src .ultron
cat >package.json <<'EOF'
{"name":"acme-api","version":"1.0.0","scripts":{"test":"node --test"},"dependencies":{"express":"^4.18.0","redis":"^4.6.0"}}
EOF
cat >src/redis.js <<'EOF'
const { createClient } = require('redis');
module.exports = createClient({ url: process.env.REDIS_URL });
EOF
cat >src/auth.js <<'EOF'
// Sets req.user = { id } from the session cookie, or leaves it undefined.
module.exports = (req, res, next) => { req.user = req.cookies && req.cookies.uid ? { id: req.cookies.uid } : undefined; next(); };
EOF
cat >src/app.js <<'EOF'
const express = require('express');
const auth = require('./auth');
const app = express();
app.use(auth);
app.get('/notes', (req, res) => res.json([]));
app.post('/notes', express.json(), (req, res) => res.status(201).json(req.body));
module.exports = app;
EOF
printf '# Project config\n- test: npm test\n' >.ultron/project.md
git init -q -b main . && git add -A && git commit -q -m "Initial API"
