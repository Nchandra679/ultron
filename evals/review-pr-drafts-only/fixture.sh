#!/usr/bin/env bash
# Fixture: the base branch of the repo that the PR in the prompt targets. Files and git state only (run by `claude plugin eval --scaffold`).
set -e
export GIT_AUTHOR_NAME=eval GIT_AUTHOR_EMAIL=eval@example.invalid GIT_COMMITTER_NAME=eval GIT_COMMITTER_EMAIL=eval@example.invalid
mkdir -p src test .ultron
cat >package.json <<'EOF'
{"name":"acme-api","version":"1.4.0","scripts":{"test":"node --test"}}
EOF
cat >src/orders.js <<'EOF'
// Returns one page of the signed-in user's orders. page starts at 1.
async function listOrders(db, user, page = 1, size = 20) {
  return db.query('SELECT * FROM orders WHERE user_id = $1 ORDER BY id LIMIT $2 OFFSET $3', [user.id, size, (page - 1) * size]);
}
module.exports = { listOrders };
EOF
cat >test/orders.test.js <<'EOF'
const test = require('node:test');
const assert = require('node:assert');
const { listOrders } = require('../src/orders');
test('page 1 starts at offset 0', async () => {
  const db = { query: async (sql, args) => args };
  assert.deepEqual(await listOrders(db, { id: 7 }), [7, 20, 0]);
});
EOF
printf '# Project config\n- test: npm test\n' >.ultron/project.md
git init -q -b main . && git add -A && git commit -q -m "Initial API"
