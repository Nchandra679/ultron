---
description: Pre-merge gate: verify, test gaps, security, docs, review, then record lessons
---
1. Apply the `verify` skill.
2. Launch the `tester` agent; add missing tests for gaps it finds.
3. If the diff touches auth, input, data, dependencies, or secrets, launch the `security-reviewer` agent.
4. Apply the `docs` skill.
5. Launch the `reviewer` agent on the current diff and address all BLOCKER items.
6. If you changed code in steps 2-5, re-run `verify` and the `reviewer` once more. Allow at most two fix-and-review rounds. If a BLOCKER is still open after the second, stop and report it instead of looping.
7. Apply the `remember` skill.
Report what passed, what failed, what was not run, and any BLOCKER left open. Then offer `/ultron:pr`; do not offer it while a BLOCKER is open.
