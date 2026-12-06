---
name: test
description: Use to decide what to test and to add coverage beyond unit tests: integration, e2e, edge cases, regression, flaky-test triage.
---
# Test strategy

1. Read `.ultron/project.md` for test commands; otherwise detect them (package.json, Makefile, pyproject, go.mod).
2. Map acceptance criteria to tests. Pick the lowest level that proves each one: unit, then integration, then e2e.
3. Cover: happy path, boundaries, empty/null, error paths, concurrency/ordering, permissions.
4. Prefer real dependencies or fakes over mocks of your own code. Keep tests deterministic: no sleeps, no network, fixed clocks and seeds.
5. Run coverage if available and report gaps on changed code, not a global number.
6. Flaky test: reproduce in a loop, find the shared state or timing cause, fix it. Never retry-until-green or skip without saying so.
7. Report: what was added, what ran, what was not covered.
