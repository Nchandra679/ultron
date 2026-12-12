#!/usr/bin/env bash
# Fixture: a cart whose test broke after a rename in the order model. Files and git state only (run by `claude plugin eval --scaffold`).
set -e
export GIT_AUTHOR_NAME=eval GIT_AUTHOR_EMAIL=eval@example.invalid GIT_COMMITTER_NAME=eval GIT_COMMITTER_EMAIL=eval@example.invalid
mkdir -p src .ultron
mkdir -p test
cat >package.json <<'EOF'
{"name":"acme-shop","version":"1.0.0","scripts":{"test":"node --test"}}
EOF
cat >src/order.js <<'EOF'
exports.makeOrder = (items) => ({ items, shipping: { total: 5 } });
EOF
cat >src/cart.js <<'EOF'
exports.calcTotal = (order) =>
  order.items.reduce((sum, i) => sum + i.price * i.qty, 0) + order.shipping.total;
EOF
cat >test/cart.test.js <<'EOF'
const test = require('node:test');
const assert = require('node:assert');
const { makeOrder } = require('../src/order');
const { calcTotal } = require('../src/cart');
test('adds shipping to the item total', () => {
  assert.strictEqual(calcTotal(makeOrder([{ price: 10, qty: 2 }])), 25);
});
EOF
printf '# Project config\n- test: npm test\n' >.ultron/project.md
git init -q -b main . && git add -A && git commit -q -m "Add cart totals"
cat >src/order.js <<'EOF'
exports.makeOrder = (items) => ({ items, delivery: { total: 5 } });
EOF
git commit -q -am "Rename shipping to delivery in the order model"
