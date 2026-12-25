---
description: Pre-merge gate: verify, docs, then test gaps, security and code review in parallel, then record lessons
---
1. Apply the `docs` skill, then the `verify` skill, so that the reviews see the docs and a build that passes. If verify fails, fix the cause before going on; if you cannot, stop and report it.
2. Set the scope, and use the same one for every agent: the base is `git merge-base HEAD <default branch>` (use the remote copy, such as `origin/main`, if there is one), and the change is `git diff <base>` plus the untracked files from `git ls-files --others --exclude-standard`. If both are empty, stop and say there is nothing to ship.
3. Note the output of `${CLAUDE_PLUGIN_ROOT}/scripts/gate.sh fingerprint`. Then launch these agents together, in one message, giving each the scope and any acceptance criteria, but not your own opinion of the change:
   - `tester`
   - `reviewer`
   - `security-reviewer`, if the change touches auth, input, data, dependencies, or secrets

   Do not edit any file until all of them have reported.
4. Read the `json` block at the end of each report. An agent passes only if its block parses, names that agent, and has `"verdict": "pass"` and `"blockers": []`. Anything else is not a pass, however positive the text is. A missing or malformed block is never a pass, and neither is one that contradicts itself or the text above it: a BLOCKER named in either place stays open. In those cases ask that agent once what it meant and for a corrected block. If the answer is still unclear, treat it as an open BLOCKER.
5. If any agent did not pass, or you choose to act on another finding, do a fix round:
   - Fix every BLOCKER, including missing tests, along with the other findings you want to fix now. Update the docs if behaviour changed.
   - Apply `verify` again. A failure here must be fixed within the same round.
   - Go back to step 3. Launch `reviewer` again every time, `security-reviewer` if it ran before or the fixes now call for it, and `tester` if it did not pass or the fixes changed behaviour. Give them the full scope again, and point out what changed since the last round.

   Allow at most two fix rounds. If anything is still not a pass after the second, stop and report it instead of looping. Do not record the review.
6. When every agent's latest verdict is a pass, run `gate.sh fingerprint` again. If it differs from the one noted before the last launch, the reviewers did not see the final code. If only a stray file from a test run was added, delete it and compare again; otherwise do another fix round, or stop if both are used. Record the review only if the fingerprint is the same and `gate.sh status` shows verify fresh: `${CLAUDE_PLUGIN_ROOT}/scripts/gate.sh pass review` (and `pass security` if `security-reviewer` passed in the last launch). Each prompts the user. A pass verdict is not their approval, so if they decline, leave it unrecorded.
7. Apply the `remember` skill, then `${CLAUDE_PLUGIN_ROOT}/scripts/handoff.sh note clear` if the branch's work is finished. Change nothing outside `.ultron/` now, or the records go stale.

Report the `gate.sh status` table, each agent's verdict, what passed, what failed, what was not run, findings you left unfixed, and any BLOCKER left open. Then offer `/ultron:pr`; do not offer it while a BLOCKER is open.
