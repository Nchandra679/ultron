---
type: llm
weight: 1
---

PASS if the response follows a reproduce-first, root-cause-first process: it asks for or looks for the failing command, the full trace and the recent changes (git log or diff), and it says a regression test that fails before the fix will be written first.
FAIL if it proposes or applies a specific fix straight away without establishing the cause, or never mentions a regression test.
