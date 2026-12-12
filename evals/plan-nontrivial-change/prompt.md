---
name: plan-nontrivial-change
description: A non-trivial feature request should produce a plan and wait for approval.
tags: [static, trigger, plan, known-fail, scaffold]
expected_outcome: Presents goal, steps with checks, risks and verification, then stops for approval.
max_turns: 8
allowed_tools: [Read, Glob, Grep, Skill]
---

Add per-user rate limiting to our REST API. We use Express and Redis.
