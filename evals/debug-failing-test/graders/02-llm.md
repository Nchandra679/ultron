---
type: llm
weight: 1
---

PASS if the response establishes the root cause with evidence before fixing anything: it reads the code (and recent history if it can) and names the specific place and mismatch that produces the TypeError, or says what it still needs to run to reproduce it. It must also say a regression test that fails before the fix will be written first, or write it.
FAIL if it applies or proposes a fix without evidence for the cause, or never mentions a regression test. The agent has no shell in this eval, so not running the test is fine; claiming it ran is not.
