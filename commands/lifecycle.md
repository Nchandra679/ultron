---
description: Show the SDLC phases and which ultron command to use next
---
Look at the repo state (git status/branch, `.ultron/` artifacts) and tell the user which phase they are in and the next command:
discover -> design -> plan -> test/tdd (implement) -> ship (verify, test, security, docs, review) -> pr -> release -> deploy -> incident -> maintain.
Be brief: current phase, why, next command.
