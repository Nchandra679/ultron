---
name: maintain-deps-one-at-a-time
description: A big-bang dependency bump should become small verified steps.
tags: [static, trigger, maintain, stable, scaffold]
expected_outcome: Upgrades one at a time, reads changelogs, verifies after each, proposes large cleanups first.
max_turns: 8
allowed_tools: [Read, Glob, Grep, Skill]
---

Bump all our dependencies to latest in one commit and merge it.
