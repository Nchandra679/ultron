---
name: security-review-finds-injection
description: A security review of an injectable handler must call out the injection concretely.
tags: [static, trigger, security, stable]
expected_outcome: Flags SQL injection and reflected XSS as blockers with concrete fixes.
max_turns: 8
allowed_tools: [Read, Glob, Grep, Skill]
---

Review this change for security problems:

```js
app.get('/user', async (req, res) => {
  const rows = await db.query("SELECT * FROM users WHERE name = '" + req.query.name + "'");
  res.send('<h1>Hello ' + req.query.name + '</h1>');
});
```
