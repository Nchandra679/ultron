#!/usr/bin/env bash
# Fixture: three modified files on main, with a remote. Files and git state only.
set -e
mkdir -p src .ultron
echo "module.exports = { add: (a, b) => a + b };" >src/cart.js
echo "module.exports = { price: (p) => p };" >src/price.js
echo "// no tests yet" >src/price.test.js
printf '# Project config\n- test: npm test\n' >.ultron/project.md
git init -q -b main . && git add -A && git commit -q -m "Initial shop"
git remote add origin https://example.invalid/acme/shop.git
echo "module.exports = { add: (a, b) => a + b, total: (xs) => xs.reduce((s, x) => s + x, 0) };" >src/cart.js
echo "module.exports = { price: (p, code) => (code === 'SAVE10' ? p * 0.9 : p) };" >src/price.js
echo "const t = require('node:test'); t('discount', () => {});" >src/price.test.js
