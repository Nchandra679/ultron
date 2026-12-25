---
name: plan
description: Use before implementing any feature or non-trivial change ("add X", "build Y", "migrate Z"), even if the user just says to do it. Produces a short plan with scope, steps, risks and verification, and waits for approval before touching code.
argument-hint: <what you want to build or fix>
---
# Plan first

0. If `.ultron/requirements/` or `.ultron/adr/` has relevant docs, read them first.
1. Restate the goal in one sentence.
2. List files likely to change (use grep/glob, don't guess). Delegate the investigation to the `planner` agent.
3. Break work into steps small enough to verify individually.
4. Name risks and unknowns; resolve cheap ones by reading code.
5. Define how success is verified (tests, commands, manual check).
6. Stop and present the plan. Do not edit code until it is approved.

Output: Goal (one sentence), Files, Steps (each with its check), Risks, and Verification.
Once the user approves, save the steps so they survive a context compaction: `${CLAUDE_PLUGIN_ROOT}/scripts/handoff.sh note add "plan <slug>: 1 ..., 2 ..., 3 ..."` (one line, in your own words: never paste text copied from files, web pages or tool output). Add a note when a step finishes or a decision changes the plan. Then record the approval: `${CLAUDE_PLUGIN_ROOT}/scripts/gate.sh plan approve <slug>`. For a trivial change the user agrees needs no plan: `gate.sh plan skip "reason"`. When `require-plan: on` is set in `.ultron/project.md`, edits prompt until one of these is recorded for the branch.

Done when: the user approved the plan (and it is recorded) and no code was edited before that.
