---
name: verify
description: Use before claiming work is done. Runs build, lint, tests, and reviews the diff.
---
# Verification gate

1. Run the project's build, lint, and test commands. Use `.ultron/project.md` if present, else detect (package.json / Makefile / pyproject / go.mod).
2. Review `git diff` for debug code, stray files, secrets, and unrelated changes.
3. Report results honestly: what passed, what failed, what was not run.
4. Only say "done" if every check passed or the gaps are stated.

Output: a table of check, command, and result (pass, fail, or not run).
Done when: every check passed or each gap is stated. If a command cannot be determined, say so instead of inventing one. Only then say the work is done.
