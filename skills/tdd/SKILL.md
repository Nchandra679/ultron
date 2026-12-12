---
name: tdd
description: Use when implementing features or fixing bugs. Write a failing test first, then the minimal code to pass, then refactor.
---
# Test-driven loop

1. Write a failing test that captures the behavior. Run it; confirm it fails for the right reason.
2. Write the minimal implementation to pass.
3. Run the full relevant test suite.
4. Refactor with tests green.
5. Never weaken or delete a test to make it pass without saying so explicitly.

Output: the failing test, the minimal change, and the green run.
Done when: the new behavior has a test that failed first and passes now, and the full relevant suite is green.
