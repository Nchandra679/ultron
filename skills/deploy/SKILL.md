---
name: deploy
description: Use when shipping a build to an environment. Pre-flight checks, staged rollout, smoke tests, rollback plan. Never deploys without approval.
---
# Deploy

1. Read `.ultron/project.md` for environments, deploy commands, health checks. If missing, ask the user and record them there.
2. Pre-flight: CI green, version/tag known, migrations reviewed and backward-compatible, config/secrets present in target env, rollback path identified.
3. Prefer staging first. Production requires the user's explicit yes in this conversation, for this deploy.
4. Show the exact commands and target before running. Do not run anything destructive (drop, force, delete) as part of a deploy without separate approval.
5. After deploy: run smoke tests and health checks, watch error rate/logs for the agreed window.
6. If checks fail, roll back first, diagnose second. Report what happened, honestly.
7. Never print or log secrets.

Output: the pre-flight result, the exact commands run, smoke-test and health-check results, and the rollback path.
Done when: health checks pass for the agreed window, or you rolled back and reported why. Nothing ran in production without the user's yes for this deploy.
