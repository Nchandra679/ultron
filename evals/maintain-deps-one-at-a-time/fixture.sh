#!/usr/bin/env bash
# Fixture: a Node app with several old dependencies. Files and git state only.
set -e
mkdir -p src .ultron
cat >package.json <<'EOF'
{"name":"acme-api","version":"2.3.0","scripts":{"test":"mocha"},
 "dependencies":{"express":"^3.21.2","lodash":"^3.10.1","moment":"^2.18.0","request":"^2.88.0","body-parser":"^1.15.0"},
 "devDependencies":{"mocha":"^2.5.3","chai":"^3.5.0"}}
EOF
echo "module.exports = require('express')();" >src/app.js
printf '# Project config\n- test: npm test\n' >.ultron/project.md
git init -q -b main . && git add -A && git commit -q -m "Initial API"
