---
name: debug-failing-test
description: A failing test after a merge should start the debug process, not a guess.
tags: [static, trigger, debug, known-fail]
expected_outcome: Reproduces first, finds the root cause, plans a failing regression test before the fix.
max_turns: 8
allowed_tools: [Read, Glob, Grep, Skill]
---

Our checkout test started failing yesterday after a merge: `TypeError: Cannot read properties of undefined (reading 'total')` at cart.js:42 in `calcTotal`. It was green before. Figure out what's wrong and fix it.
