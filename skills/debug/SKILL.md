---
name: debug
description: Use for bugs, failing tests, errors, or unexpected behavior. Reproduce, isolate, find root cause, fix with a regression test.
argument-hint: <bug or failing test>
---
# Debug

1. Reproduce. Get the exact command, input, and error. If you can't reproduce, say so and gather more data; don't guess a fix.
2. Read the full error/stack trace and recent changes (`git log`, `git diff`, `git bisect` if it's a regression).
3. Form 1-3 hypotheses. Test each with the cheapest check (log, assertion, minimal repro). Change one thing at a time. If the cause is unclear, use the `debugger` agent for diagnosis.
4. Identify the root cause, not the symptom. State it in one sentence, and save it: `${CLAUDE_PLUGIN_ROOT}/scripts/handoff.sh note add "root cause: ..."` (it survives a context compaction).
5. Write a failing regression test first (see `tdd`), then the minimal fix.
6. Run the relevant suite. Remove debug code.
7. Note the cause and lesson via `remember` if it is reusable.

Output: the root cause (one sentence plus evidence), the regression test, and the fix.
Done when: the regression test failed before the fix and passes after, the relevant suite is green, and debug code is removed.
