---
name: discover
description: Use when the user describes a feature, idea or vague need ("we need better search", "users want X", "improve Y") before any design or code. Turns it into requirements with testable acceptance criteria.
argument-hint: <idea or problem>
---
# Discover: requirements

1. Restate the problem and who it is for in two sentences.
2. Read the relevant code and `.ultron/` first. Then ask the user the few questions that change the design (max 5). Don't ask what the code can answer.
3. Write `.ultron/requirements/<slug>.md` from `${CLAUDE_PLUGIN_ROOT}/templates/requirements.md`. The slug is short, lowercase, hyphenated (`search-filters`). If the file exists, update it instead of creating a second one. Set `status: draft`.
4. Write acceptance criteria that a test could check. Each one names a state, an action, and an observable result.
   - Weak: "Search should be fast."
   - Testable: "AC2: Given 10k indexed documents, when a user searches a single term, then the first page returns in under 300 ms at p95."
5. List open questions and assumptions explicitly; do not bury them in prose.
6. Stop and get approval. On approval set `status: approved`. Next step: `design` for anything non-trivial, otherwise `plan`.

Output: `.ultron/requirements/<slug>.md` and a three-line summary (goal, scope, open questions).
Done when: every acceptance criterion is testable, scope and out-of-scope are both filled, and the user has approved the file.
