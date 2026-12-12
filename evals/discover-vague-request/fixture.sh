#!/usr/bin/env bash
# Fixture: a small notes app whose search is a plain substring match. Files and git state only.
set -e
mkdir -p src .ultron
cat >package.json <<'EOF'
{"name":"acme-notes","version":"1.0.0","scripts":{"test":"node --test"},"dependencies":{"express":"^4.18.0"}}
EOF
cat >src/search.js <<'EOF'
// Case-sensitive substring match over every note body.
function search(notes, query) {
  return notes.filter((n) => n.body.includes(query));
}
module.exports = { search };
EOF
cat >src/server.js <<'EOF'
const express = require('express');
const { search } = require('./search');
const app = express();
const notes = [];
app.get('/search', (req, res) => res.json(search(notes, req.query.q || '')));
module.exports = app;
EOF
printf '# Project config\n- test: npm test\n' >.ultron/project.md
git init -q -b main . && git add -A && git commit -q -m "Initial notes app"
