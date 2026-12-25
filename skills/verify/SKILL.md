---
name: verify
description: Use before claiming work is done. Runs build, lint, tests, and reviews the diff.
---
# Verification gate

1. If `.ultron/project.md` has build, lint or test commands, run `${CLAUDE_PLUGIN_ROOT}/scripts/gate.sh run verify`: it runs them and records a passing result for this exact code (the first run in a repo, or after the commands change, is refused until you show the commands to the user and, on their OK, run `${CLAUDE_PLUGIN_ROOT}/scripts/gate.sh trust <id>` on its own, with the id printed with the commands; the commands run with their privileges), which the Stop hook and `/ultron:pr` check. Otherwise detect the commands (package.json / Makefile / pyproject / go.mod), run them yourself, and record `${CLAUDE_PLUGIN_ROOT}/scripts/gate.sh pass verify --manual "what you ran"`. Any edit afterwards makes the record stale, so run it last. Build output must be gitignored, or it changes the fingerprint and stales the gate.
2. Review `git diff` for debug code, stray files, secrets, and unrelated changes.
3. Report results honestly: what passed, what failed, what was not run.
4. Only say "done" if every check passed or the gaps are stated.

Output: a table of check, command, and result (pass, fail, or not run).
Done when: `gate.sh status` shows verify fresh, every check passed or each gap is stated. If a command cannot be determined, say so instead of inventing one. Only then say the work is done.
