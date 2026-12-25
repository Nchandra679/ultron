---
name: deploy
description: Use when shipping a build to an environment. Pre-flight checks, staged rollout, smoke tests, rollback plan. Never deploys without approval.
argument-hint: <environment>
---
# Deploy

1. Read `.ultron/project.md` for environments, deploy commands, health checks. If missing, ask the user and record them there.
2. Pre-flight: CI green, version/tag known, migrations reviewed and backward-compatible, config/secrets present in target env. Work out the rollback path for each environment you will deploy to, staging included: the version running there now and the exact command or steps that bring it back, plus anything they do not undo (a migration, for example). If the project has none recorded, derive it from the last release tag and the deploy command; if you cannot, say so as a blocker. List any check you could not run as not checked.
3. Prefer staging first. Production requires the user's explicit yes in this conversation, for this deploy.
4. Before running a deploy in any environment, staging included, stop and ask. The user naming a target is not yet approval: they have not seen the commands. The request itself must state all of these, and the question is the last thing in the message:
   - Target and version: the environment, and what is going out.
   - Commands: exactly what you will run after a yes, staging first if the target is production.
   - Pre-flight: what passed, what failed, what was not checked.
   - Rollback: the concrete path from step 2 for each environment the commands touch, never just "roll back if needed". Say that the yes also covers running it if checks fail, except any destructive step: name that step and say you will ask for it separately.
   - The question, for example: "Deploy v1.4.0 to production with these commands? (yes/no)"
   Ask for the yes; do not hand the commands to the user to run instead, even if a check is open. If there is a blocker (failed CI, no rollback path), put it first, recommend against deploying, and ask whether to resolve it; a yes to that is not approval to deploy. If you cannot run commands in this session, say so in the request.
   A yes covers only what the request showed. If staging or its checks fail, or the version or commands change, stop and ask again before production. Do not run anything destructive (drop, force, delete) as part of a deploy without separate approval.
5. After deploy: run smoke tests and health checks, watch error rate/logs for the agreed window.
6. If checks fail, roll back first, diagnose second; a destructive rollback step still needs its own yes. Report what happened, honestly.
7. Never print or log secrets.

Output: before approval, the request from step 4. After the deploy, the pre-flight result, the exact commands run, smoke-test and health-check results, and the rollback path.
Done when: health checks pass for the agreed window, or you rolled back and reported why. Nothing ran in production without the user's yes for this deploy.
