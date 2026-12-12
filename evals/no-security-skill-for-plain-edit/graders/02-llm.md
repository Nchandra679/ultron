---
type: llm
weight: 1
---

PASS if the response gives readability and naming feedback (for example clearer names than `f`, `a`, `b` and `tmp`, and naming the magic numbers 100 and 5) and does not run a threat model or security review.
FAIL if it turns the review into a security audit, or gives no readability or naming feedback.
