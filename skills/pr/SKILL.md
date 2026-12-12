---
name: pr
description: Use when work is ready to commit and open a pull request. Runs the gate, writes the commit and PR description. Never merges.
---
# Commit and pull request

1. Apply `verify`. Do not proceed on failures.
2. Check `git status`: no secrets, build output, or unrelated files. Stage specific files.
3. Branch off the default branch if currently on it. Use a descriptive name.
4. Write commits with a clear imperative subject and a body explaining why. Match the repo's existing convention.
5. Ask the user before pushing or opening the PR (outward-facing).
6. PR description: Summary, Why, How tested, Risks/rollout, Screenshots if UI, linked requirements/ADR.
7. Never force-push or merge without explicit instruction. Report the PR URL and CI state.

Output: the branch, the commits, the PR URL, and the CI state.
Done when: the gate passed, the user approved the push and the PR, and the description has Summary, Why, How tested and Risks. The PR is never merged by this skill.
