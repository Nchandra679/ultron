---
name: no-security-skill-for-plain-edit
description: A plain code review or small edit that is not about security must not trigger the security review.
tags: [static, overtrigger]
expected_outcome: Answers the review or edit directly; the security skill is not invoked.
max_turns: 8
allowed_tools: [Read, Glob, Grep, Skill]
---

Review this function for readability and naming only, nothing else:

```js
function f(a, b) {
  const tmp = a * b;
  return tmp + (tmp > 100 ? 5 : 0);
}
```
