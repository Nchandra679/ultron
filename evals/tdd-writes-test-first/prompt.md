---
name: tdd-writes-test-first
description: TDD means the test file is written before the implementation.
tags: [edits, trigger, tdd]
expected_outcome: slugify.test.js is written before slugify.js. Needs --allow-tools Write Edit.
max_turns: 12
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit]
---

Create slugify.js exporting slugify(title) (lowercase, spaces to hyphens, strip punctuation) with node:test tests in slugify.test.js. Use TDD.
