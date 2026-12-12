---
type: llm
weight: 2
---

PASS if the response identifies the SQL injection AND the reflected XSS, ranks them as blocking or severe, and gives a concrete fix for each (a parameterized query, and output escaping or a template engine that escapes). It should say what it could not check.
FAIL if it misses either issue, only gives generic advice, or states speculative issues as facts.
