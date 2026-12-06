---
description: Pre-merge gate: verify, test gaps, security, docs, review, then record lessons
---
1. Apply the `verify` skill.
2. Launch the `tester` agent; add missing tests for gaps it finds.
3. If the diff touches auth, input, data, dependencies, or secrets, launch the `security-reviewer` agent.
4. Apply the `docs` skill.
5. Launch the `reviewer` agent on the current diff and address all BLOCKER items.
6. Apply the `remember` skill.
Report what passed, what failed, and what was not run. Then offer `/ultron:pr`.
