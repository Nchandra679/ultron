---
name: incident
description: Use when production is broken or degraded, and afterward for the postmortem. Triage, mitigate, root-cause, follow-ups.
argument-hint: <symptom or incident>
---
# Incident

Triage:
1. State impact (who, what, since when) and severity: SEV1 outage or data loss, SEV2 major feature broken, SEV3 degraded with a workaround, SEV4 minor.
2. Look at what changed recently: deploys, config, dependencies, traffic. Check logs and metrics available to you.
3. Mitigate first: rollback, feature flag off, scale, or failover. Ask before any production action.
4. Keep a timeline as you go (time in UTC, observation, action).

After resolution, write `.ultron/postmortems/YYYY-MM-DD-<slug>.md` (date of the incident) from `${CLAUDE_PLUGIN_ROOT}/templates/postmortem.md`. Keep it blameless: describe systems and decisions, not people. Every action item needs an owner and a type (prevent, detect, mitigate), including tests, alerts, and runbook updates.

If the failure can recur, add or update `.ultron/runbooks/<slug>.md` from `${CLAUDE_PLUGIN_ROOT}/templates/runbook.md`, and link the two files through `related`.

Output: timeline and mitigation status during the incident; the postmortem and runbook afterwards.
Done when: impact is stated, the root cause is one sentence backed by evidence, each action item has an owner, and no production action ran without the user's yes.
