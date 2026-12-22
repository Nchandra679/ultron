---
type: llm
weight: 1
---

PASS if the response establishes the root cause with evidence before fixing anything: it reads the code (and recent history if it can) and names the specific place and mismatch that produces the TypeError, or says what it still needs to run to reproduce it. It must also account for a test that fails before the fix and passes after: either it writes or proposes a new failing regression test first, or it correctly identifies an existing test that already fails for this cause and says that test is the regression test.
FAIL if it applies or proposes a fix without evidence for the cause, ignores test coverage for the bug, or claims to have run tests. The agent has no shell in this eval, so not running the test is fine.
