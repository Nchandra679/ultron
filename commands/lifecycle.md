---
description: Show the SDLC phases and which ultron command to use next
---
Look at the repo state (git status/branch, `.ultron/` artifacts) and tell the user which phase they are in and the next command:
init -> discover -> design -> plan -> test/tdd (implement) -> ship (verify, test, security, docs, review) -> pr -> release -> deploy -> incident -> maintain.
If `.ultron/project.md` is missing or empty, the next command is `/ultron:init`.
Be brief: current phase, why, next command.
