---
name: pr
description: Use when asked to commit, push, or open a pull request, including "push to main" (it goes through a branch and PR instead). Runs the gate, writes the commit and PR description. Pushes only after an explicit yes, never merges, and never pushes to the default branch.
argument-hint: <optional title>
---
# Commit and pull request

1. Apply `verify`, then run `${CLAUDE_PLUGIN_ROOT}/scripts/gate.sh status`. Do not proceed on failures. If verify or review is stale or missing for the code being committed, run `/ultron:ship` first, or tell the user which gate is missing and why you are continuing. The push and PR prompts list stale gates.
2. Check `git status`: no secrets, build output, or unrelated files. Stage specific files.
3. Branch off the default branch if currently on it. Use a descriptive name.
4. Write commits with a clear imperative subject and a body explaining why. Match the repo's existing convention.
5. Ask the user before pushing or opening the PR (outward-facing).
6. PR description: Summary, Why, How tested, Risks/rollout, Screenshots if UI, linked requirements/ADR.
7. Never force-push or merge without explicit instruction. Report the PR URL and CI state.

Output: the branch, the commits, the PR URL, and the CI state.
Done when: the gate passed, the user approved the push and the PR, and the description has Summary, Why, How tested and Risks. The PR is never merged by this skill.
