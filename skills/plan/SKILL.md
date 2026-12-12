---
name: plan
description: Use before any non-trivial change. Produces a short written plan with scope, steps, risks, and test strategy before touching code.
---
# Plan first

0. If `.ultron/requirements/` or `.ultron/adr/` has relevant docs, read them first.
1. Restate the goal in one sentence.
2. List files likely to change (use grep/glob, don't guess).
3. Break work into steps small enough to verify individually.
4. Name risks and unknowns; resolve cheap ones by reading code.
5. Define how success is verified (tests, commands, manual check).
6. Stop and present the plan. Do not edit code until it is approved.

Output: Goal (one sentence), Files, Steps (each with its check), Risks, and Verification.
Done when: the user approved the plan and no code was edited before that.
