---
name: discover
description: Use at the start of a feature or vague request. Turns an idea into clear requirements with acceptance criteria before any design or code.
---
# Discover: requirements

1. Restate the problem and who it is for in two sentences.
2. Ask the user the few questions that change the design (max 5). Don't ask what the code can answer; read it first.
3. Write `.ultron/requirements/<slug>.md` with:
   - Problem and goal
   - In scope / out of scope
   - User stories or use cases
   - Acceptance criteria (testable, each one verifiable)
   - Non-functional needs (performance, security, accessibility, compatibility)
   - Open questions and assumptions
4. Stop and get approval. Next step: `design` for anything non-trivial, otherwise `plan`.
