---
description: Security review of current changes
argument-hint: 
---
Launch the `security-reviewer` agent on the current diff and address BLOCKER items. It passes only if the `json` block at the end of its report parses and has `"verdict": "pass"` and `"blockers": []`; a missing or malformed block is never a pass, and a BLOCKER named in the text stays open whatever the block says. After any fix, launch the agent again on the full diff, at most twice. Record `${CLAUDE_PLUGIN_ROOT}/scripts/gate.sh pass security` only when its latest report is a pass and nothing changed since; otherwise report what is open.
