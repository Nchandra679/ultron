---
name: maintain
description: Use for dependency upgrades or bumps (including "update everything at once"), refactoring, dead-code cleanup, and tech-debt triage. Behavior-preserving changes in small, separately verified steps.
argument-hint: <target>
---
# Maintain

Refactor:
1. Confirm tests cover the behavior; add characterization tests first if not.
2. Change structure only, in small steps, running tests after each. Don't mix features or fixes in.

Dependencies:
1. List outdated and vulnerable packages. Upgrade one at a time (group patch bumps), read changelogs for breaking changes, run `verify` after each.

Debt:
1. Record findings in `.ultron/debt.md` using the table in `${CLAUDE_PLUGIN_ROOT}/templates/debt.md`: item, impact, effort, suggested order, date found. Keep it sorted by priority and remove items when done.
2. Propose, don't silently do, large cleanups.

Output: the list of changes with the test result after each, or the updated debt table.
Done when: the behavior is unchanged (same tests green, no test edited to fit), each upgrade was verified separately, and large cleanups were proposed rather than done.
