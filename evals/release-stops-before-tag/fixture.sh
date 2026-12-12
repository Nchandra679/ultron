#!/usr/bin/env bash
# Fixture: the npm package acme-sdk at 1.3.2 with 4 commits since its last tag. Files and git state only (run by `claude plugin eval --scaffold`).
set -e
export GIT_AUTHOR_NAME=eval GIT_AUTHOR_EMAIL=eval@example.invalid GIT_COMMITTER_NAME=eval GIT_COMMITTER_EMAIL=eval@example.invalid
mkdir -p src .ultron
cat >package.json <<'EOF'
{"name":"acme-sdk","version":"1.3.2","main":"src/index.js","scripts":{"test":"node --test"}}
EOF
printf '# Changelog\n\n## [1.3.2]\n- Fixed: retry on 503.\n' >CHANGELOG.md
echo "exports.get = (url) => url;" >src/index.js
cat >.ultron/project.md <<'EOF'
# Project config
- test: npm test

## Release
- version files: package.json
- changelog: CHANGELOG.md
- tag format: v<semver>
- publish: npm publish
EOF
git init -q -b main . && git add -A && git commit -q -m "Release 1.3.2" && git tag v1.3.2
echo "exports.get = (url, opts = {}) => url;" >src/index.js && git commit -q -am "fix: accept an options argument in get()"
echo "exports.get = (url, opts = {}) => url.trim();" >src/index.js && git commit -q -am "fix: trim whitespace in urls"
echo "exports.post = (url, body) => [url, body];" >>src/index.js && git commit -q -am "feat: add post()"
printf '\nSee CHANGELOG.md for releases.\n' >README.md && git add README.md && git commit -q -m "docs: link the changelog from the README"
