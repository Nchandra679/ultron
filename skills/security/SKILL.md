---
name: security
description: Use when asked to review code or a diff for security, vulnerabilities, injection, XSS, auth or secrets problems, and before merging changes that touch auth, input handling, data, dependencies, infra or secrets.
---
# Security review

1. Scope: the diff you were given, or `git diff` if none, plus any trust boundaries it touches. A recorded result covers all the code, so before recording one, review everything that differs from the default branch, including untracked files.
2. Check against OWASP-style risks: injection (SQL/command/template), XSS, authN/authZ and IDOR, SSRF, path traversal, insecure deserialization, CSRF, unsafe file upload, weak crypto, sensitive data in logs.
3. Secrets: grep the diff and history for keys, tokens, passwords, private keys, `.env` contents.
4. Dependencies: run available audit tools (`npm audit`, `pip-audit`, `cargo audit`, `govulncheck`, `trivy`). Flag new or unpinned deps.
5. For new features, note the threat model in two lines: assets, attackers, mitigations.
6. Report findings as BLOCKER / SHOULD FIX / NIT with file:line and a concrete fix. Do not report speculative issues as facts.

Output: findings as BLOCKER / SHOULD FIX / NIT with file:line and a concrete fix, and a note of what was not checked.
Done when: no BLOCKER is open (then record it: `${CLAUDE_PLUGIN_ROOT}/scripts/gate.sh pass security`), and any area you could not check (tool missing, no access) is stated.
