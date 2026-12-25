---
name: design
description: Use for changes that affect architecture, data models, APIs, or have more than one reasonable approach. Produces a short design and an ADR.
argument-hint: <feature or change>
---
# Design

1. Read the requirements (`.ultron/requirements/`) and the relevant code. Cite files inspected. Delegate the investigation to the `architect` agent.
2. Propose 2-3 approaches. For each: how it works, tradeoffs, risk, effort.
3. Recommend one and say why.
4. Cover: data model, interfaces/APIs, failure modes, security and privacy, migration/rollback, observability, test strategy. Say "n/a" for any that do not apply, don't skip silently.
5. Record the decision in `.ultron/adr/NNNN-<slug>.md` from `${CLAUDE_PLUGIN_ROOT}/templates/adr.md`.
   - `NNNN` is the highest existing number in `.ultron/adr/` plus one, zero-padded to four digits (`0001` if none).
   - Set `status: proposed`; set `related` to the requirements file. Add the ADR to that file's `related` too.
   - To change an earlier decision, write a new ADR and mark the old one `superseded by NNNN`. Do not edit history.
6. Stop for approval. Once decided, save one line for compaction: `${CLAUDE_PLUGIN_ROOT}/scripts/handoff.sh note add "ADR NNNN: <decision> because <reason>"`. On approval set `status: accepted`. Then use `plan` to break it into steps.

Output: the ADR file plus a short comparison of the approaches considered.
Done when: the ADR has a recommended decision with alternatives and consequences filled in, and the user has approved or rejected it.
