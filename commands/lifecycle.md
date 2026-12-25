---
description: Show the SDLC phases and which ultron command to use next
---
If the session context already contains an `ultron status` line (added by the SessionStart hook), start from it instead of re-deriving the state.
Otherwise look at the repo state (git status/branch, `.ultron/` artifacts) and tell the user which phase they are in and the next command:
init -> discover -> design -> plan -> test/tdd (implement) -> ship (verify, test, security, docs, review) -> pr -> release -> deploy -> incident -> maintain.
Two commands sit beside this path: `/ultron:review-pr` to review someone else's pull request, and `/ultron:migrate` for a change to a database that already holds data (after design if the model is undecided; it writes its own plan, and its rollouts go through deploy).
If `.ultron/project.md` is missing or empty, the next command is `/ultron:init`.
Be brief: current phase, why, next command.
