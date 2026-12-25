---
description: Security review of current changes
argument-hint: 
---
Note the output of `${CLAUDE_PLUGIN_ROOT}/scripts/gate.sh fingerprint`, then launch the `security-reviewer` agent on everything that differs from the default branch: `git diff <base>`, where the base is `git merge-base HEAD <default branch>` (the remote copy if there is one), plus untracked files. Address BLOCKER items. It passes only if the `json` block at the end of its report parses and has `"verdict": "pass"` and `"blockers": []`; a missing or malformed block is never a pass, and a BLOCKER named in the text stays open whatever the block says. After any fix, note the fingerprint and launch the agent again on the full diff, at most twice. Record `${CLAUDE_PLUGIN_ROOT}/scripts/gate.sh pass security` only when its latest report is a pass and the fingerprint is still the one noted before that launch; otherwise report what is open.
