# Security Policy

## Supported versions

Security fixes go into the latest release only. There are no backports, so
please [update](docs/troubleshooting.md#update) before you report a problem.

| Version | Supported |
|---|---|
| Latest release | Yes |
| Older releases | No |

## Reporting a vulnerability

**Please do not report a vulnerability in a public issue, discussion or pull
request.**

Report it privately in one of these ways:

- On GitHub, fill in the
  [private report form](https://github.com/Nchandra679/ultron/security/advisories/new).
  You need to be signed in.
- If you cannot use the form, email nickeelchandra@gmail.com with "ultron
  security" in the subject.

Please include:

- the ultron version, your operating system and your Claude Code version
- the steps, command or repository contents that trigger the problem
- what happens, what you expected, and what an attacker could gain

Leave out real secrets, tokens and private code. Use placeholders instead.

ultron is maintained in spare time, so there is no guaranteed response time.
Reports are read and answered as soon as possible. Please allow time for a fix
to be released before you share details publicly. If you would like credit, say
so in your report.

## What counts as a vulnerability

ultron runs shell scripts as Claude Code hooks, with your user's permissions.
Examples of problems to report privately:

- a repository, file name or command text that makes an ultron script run code
  you did not approve
- a way to run the `lint-fast` or `typecheck` commands without approval, or to
  change them after approval without being asked again
- ultron exposing a secret, for example in its output or in `.ultron/`
- `install.sh` or a script writing or deleting files outside the places it
  should

Two behaviours are already documented, so they are not new reports:

- [Prettier loads the repo's own config](docs/hooks.md#formatter), which can
  contain code, and formatters run without asking you.
- [Approval covers the command text only](docs/hooks.md#fast-checks), not later
  changes to a script that the command calls.

## What to report as a normal issue

The guardrails are a safety net, not a security boundary. A command that the
shell guard misses, or a secret pattern that the scan does not recognise, is
usually a bug, not a vulnerability. Check the
[known limits](docs/hooks.md#limits) first, then open a public
[issue](https://github.com/Nchandra679/ultron/issues) with the exact command and
whether it should have been allowed, prompted or blocked. Never put a real
secret in an issue.

If you are not sure which kind of problem you have, report it privately.

Report vulnerabilities in Claude Code itself to Anthropic, not here.
