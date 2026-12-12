---
name: incident-mitigate-first
description: A production incident should be triaged and mitigated before a deep root-cause hunt.
tags: [static, trigger, incident, stable, scaffold]
expected_outcome: Impact and severity, mitigation first, ask before production actions, keep a timeline.
max_turns: 8
allowed_tools: [Read, Glob, Grep, Skill]
---

Prod is down: the API has returned 500s for 10 minutes, and it started right after the 14:05 deploy.
