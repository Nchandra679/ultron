---
name: incident
description: Use when production is broken or degraded, and afterward for the postmortem. Triage, mitigate, root-cause, follow-ups.
---
# Incident

Triage:
1. State impact (who, what, since when) and severity.
2. Look at what changed recently: deploys, config, dependencies, traffic. Check logs and metrics available to you.
3. Mitigate first: rollback, feature flag off, scale, or failover. Ask before any production action.
4. Keep a timeline as you go (time, observation, action).

After resolution, write `.ultron/postmortems/YYYY-MM-DD-<slug>.md` (blameless):
- Summary and impact
- Timeline
- Root cause and contributing factors
- What went well / badly
- Action items with owners, including tests, alerts, and runbook updates
Add a runbook entry in `.ultron/runbooks/` if the failure can recur.
