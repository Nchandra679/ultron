---
name: docs
description: Use when behavior, APIs, config, or setup change. Keeps README, API docs, inline docs, and changelog accurate.
---
# Docs

1. List user-visible changes in the diff (commands, flags, config, endpoints, behavior).
2. Update the README/usage/setup docs and API reference that describe them. Fix examples and run them if possible.
3. Document the why for non-obvious code in comments or the ADR, not the what.
4. Add a CHANGELOG entry if the project keeps one.
5. Remove stale or misleading text rather than adding beside it.

Output: the list of doc files changed and the change each one documents.
Done when: every user-visible change in the diff is documented, examples were run where possible, and stale text is removed.
