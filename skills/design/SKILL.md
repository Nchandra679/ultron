---
name: design
description: Use for changes that affect architecture, data models, APIs, or have more than one reasonable approach. Produces a short design and an ADR.
---
# Design

1. Read the requirements (`.ultron/requirements/`) and the relevant code. Cite files inspected.
2. Propose 2-3 approaches. For each: how it works, tradeoffs, risk, effort.
3. Recommend one and say why.
4. Cover: data model, interfaces/APIs, failure modes, security and privacy, migration/rollback, observability, test strategy.
5. Record the decision in `.ultron/adr/NNNN-<slug>.md`: Context, Decision, Alternatives, Consequences.
6. Stop for approval. Then use `plan` to break it into steps.
