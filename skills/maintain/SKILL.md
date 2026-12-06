---
name: maintain
description: Use for refactoring, dependency upgrades, dead-code cleanup, and tech-debt triage. Behavior-preserving changes in small steps.
---
# Maintain

Refactor:
1. Confirm tests cover the behavior; add characterization tests first if not.
2. Change structure only, in small steps, running tests after each. Don't mix features or fixes in.

Dependencies:
1. List outdated and vulnerable packages. Upgrade one at a time (group patch bumps), read changelogs for breaking changes, run `verify` after each.

Debt:
1. Record findings in `.ultron/debt.md`: item, impact, effort, suggested order.
2. Propose, don't silently do, large cleanups.
