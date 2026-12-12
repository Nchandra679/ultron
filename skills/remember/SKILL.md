---
name: remember
description: Use at the end of a session or after learning something reusable. Records durable lessons to project memory.
---
# Capture what matters

Append to `.ultron/memory.md` (create it from `${CLAUDE_PLUGIN_ROOT}/templates/memory.md` if missing), under the matching heading:
- Decisions made and why
- Gotchas and commands that worked
- Conventions discovered

Rules:
1. One or two lines per entry (under 300 bytes: longer text is cut when memory is loaded), dated `YYYY-MM-DD`, written as a bullet (`- 2026-03-02: ...`). The most relevant and recent entries are loaded at the start of every session, so make each one stand alone. Example: `- 2026-03-02: integration tests need DB_URL set or they skip silently. Run via make itest.`
2. Read the file first. If a lesson is already there, update it instead of adding a near-duplicate: refresh the date and mark it `(seen 2)`, then `(seen 3)` and so on each time it recurs.
3. Skip anything derivable from the code or git history, and never record secrets.
4. When an entry reaches `(seen 3)`, propose turning it into a new skill or rule (session start also flags entries marked 3+). Do not create it without the user's yes.

Output: the entries added or changed, in one short list.
Done when: each entry is dated, non-duplicate, and useful to someone who has not seen this session; or you said there was nothing worth recording.
