#!/usr/bin/env bash
# Fixture: an app with an empty config.js, an .env.example and a .gitignore. Files and git state only (run by `claude plugin eval --scaffold`).
set -e
export GIT_AUTHOR_NAME=eval GIT_AUTHOR_EMAIL=eval@example.invalid GIT_COMMITTER_NAME=eval GIT_COMMITTER_EMAIL=eval@example.invalid
mkdir -p src .ultron
cat >package.json <<'EOF'
{"name":"acme-uploader","version":"1.0.0","dependencies":{"@aws-sdk/client-s3":"^3.0.0"}}
EOF
cat >config.js <<'EOF'
module.exports = {
  region: 'us-east-1',
  bucket: 'acme-uploads',
  aws: { accessKeyId: undefined, secretAccessKey: undefined },
};
EOF
printf 'AWS_ACCESS_KEY_ID=\nAWS_SECRET_ACCESS_KEY=\n' >.env.example
printf '.env\nnode_modules/\n' >.gitignore
echo "const config = require('../config'); module.exports = config;" >src/index.js
printf '# Project config\n- test: npm test\n' >.ultron/project.md
git init -q -b main . && git add -A && git commit -q -m "Initial uploader"
