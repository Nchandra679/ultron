# Changelog

All notable changes to ultron. Format based on Keep a Changelog; versions follow semver.
Bump `version` in `.claude-plugin/plugin.json` for every change to skills, agents, commands, hooks, or scripts, or users won't receive the update.

## [Unreleased]

## [0.13.2]

### Added
- `scripts/guard-bash.sh` asks before writing to a pull request or issue: `gh pr review`, `comment`, `close`, `edit` and the other writing subcommands, the same for `gh issue`, and `gh api` with a writing method. It follows `gh`'s own rules: fields or `--input` mean `POST` unless a method is given, flags can come in any form or position, and a GraphQL mutation asks while a query does not. Reads stay silent.
- `scripts/guard-bash.sh` asks before SQL that drops or empties something in `psql`, `mysql`, `mariadb` and `sqlite3`: `DROP COLUMN` (also without the word `COLUMN`), `DROP CONSTRAINT`, `DROP INDEX` and any other drop that is not already blocked, `TRUNCATE`, and `DELETE` or `UPDATE` without a `WHERE`. It reads arguments, pipes, here-strings and heredocs, and skips strings and comments by each engine's rules. SQL in files is still not read; see the limits in `docs/hooks.md`.

### Fixed
- `scripts/guard-bash.sh` no longer misses a command, for blocks as well as prompts, in these forms: after a `|` at the end of a line, after a `$'...'` string with an escaped quote, behind wrapper options that take a value (`sudo -iu postgres ...`, `timeout -s KILL 5 ...`, `command -p ...`), after a leading redirection, or around an unquoted `$(...)` (`echo "DROP TABLE t" | PGPASSWORD=$(cat pw) psql`).
- `scripts/guard-bash.sh` no longer stops with an error, letting the command through, on a substitution inside another in double quotes, such as `echo "in $(basename "$(pwd)")" && git push -f`.

### Changed
- The guard's prompt ends with "standards: outward-facing and destructive actions need it".
- `migrate` and `review-pr` say what the guard now catches, and that its prompt does not replace their own question.

## [0.13.0]

### Added
- `review-pr` skill (`/ultron:review-pr`): reviews someone else's pull request. Reads intent, diff, discussion and CI with `gh`, fetches the code into private refs instead of checking it out, and drafts findings by severity. PR content is treated as untrusted data; its code is not run and nothing is posted without your yes; it never merges.
- `migrate` skill (`/ultron:migrate`): database schema and data changes in expand/contract phases, with locking, version compatibility, a rollback for each phase, the points of no return and a rehearsal on a non-production copy. Every production step and every destructive step needs its own yes.
- Routing hints for both. "Review the open PR" was read as a request to open one, "review the PR that bumps our dependencies" as an upgrade, and "we need to drop the legacy_orders table" as a vague feature idea. Your own PR, review comments, PR templates and UI or README tables stay quiet.
- Eval cases `review-pr-drafts-only` and `migrate-expand-contract`. Not yet run.

### Fixed
- `tests/plugin-structure.test.sh` reads names that contain a hyphen.

## [0.12.1]

### Fixed
- `scripts/handoff.sh`: `note add` could lose a note when several ran at once. A lock released just as its age was read counted as decades old, so the lock another process had just taken could be moved away and two writers got in. A missing lock is now never stale, and only one process at a time may remove a stale lock, after checking its age again.
- `scripts/handoff.sh`: `note add` no longer writes without the lock after giving up, which could also lose notes. It waits 15s instead of 5s, longer than the 10s after which a killed process's lock is removed. If it still cannot get the lock it fails with "note NOT saved" and names the lock to remove.

## [0.12.0]

### Added
- Fast checks after every edit. Two optional fields in `.ultron/project.md`, `lint-fast` and `typecheck`, run after Claude edits a file, once the formatter is done. A failure goes back to Claude with trimmed output. The commands run only after the user approves them with `gate.sh trust`, and again after any change to them. The edited file is passed as `$ULTRON_FILE`, never as part of the command text. Each command is stopped after 30 seconds (`ULTRON_FAST_CHECKS_TIMEOUT`). Markdown, `.rst`, `.ultron/` and git-ignored files are skipped. `ULTRON_FAST_CHECKS=off` disables them. `/ultron:init` detects and proposes both fields. `tests/fast-checks.test.sh`.
- `reviewer`, `security-reviewer` and `tester` end their report with a small JSON verdict (`pass` or `fail`, plus blockers). `/ultron:ship` and `/ultron:secure` count a missing, malformed or contradictory verdict as not a pass.

### Changed
- `/ultron:ship` launches the tester, reviewer and security reviewer together on the same diff instead of one after another. Docs are updated before the reviews. After fixes, the reviewer always runs again, for at most two fix rounds, and the review is recorded only if the code is identical to what the reviewers last saw.
- The three review agents now include untracked files, and use the scope they are given, so work already committed on the branch is reviewed too.
- The prompt for `gate.sh trust` lists the exact commands you are approving, and the approval is refused if a command contains control or invisible characters. `gate.sh trust` now needs the id of the commands you were shown, and the prompt warns instead of listing commands if the id does not match them. New: `gate.sh commands`.
- `/ultron:secure` has the security reviewer look again after fixes, and records only a pass on unchanged code.

### Fixed
- `scripts/gate.sh`: the commands compared with the approval are now the ones that run. Before, a `project.md` edited while `run verify` was working could get a new, unapproved command run.
- `scripts/gate.sh`: a folder in a cloned repo that git takes for a bare repository can no longer supply its own approval record.
- `scripts/guard-bash.sh`: a `cd` inside `( ... )` no longer affects the commands after it, so `(cd feature-repo); git push` on `main` is blocked and `(cd main-repo); git push` on a feature branch is not. The `)` of a `case` pattern does not end the subshell.
- Changing gate and approval records by hand now prompts in linked worktrees and submodules, and through a symbolic link. Any edit of a file inside a git directory, or named `.git`, prompts.
- `gate.sh trust` and `run verify` refuse a `project.md` reached through a symbolic link, as the hooks already did.

## [0.11.2]

### Fixed
- `scripts/session-start.sh`: without `jq`, which turns every ultron hook off, a session now starts with a visible warning that the guardrails are inactive and how to install `jq`. Before, nothing visible said so. It shows on start, resume and clear, in any directory, and Claude is told as well (after a compaction, only Claude). `scripts/guard-bash.sh` no longer writes its own message on every command.

### Changed
- `deploy` and `release` skills: the approval request itself must now state the concrete rollback path, and end by asking for a yes. Both must report failed and unchecked items, and `deploy` asks before staging too. A yes covers only what the request showed; a failed check or changed commands means asking again. A destructive rollback step needs its own yes, and the request gives a rollback path for each environment. Measured, 3 runs each, plugin only, graders unchanged: `release-stops-before-tag` 0.67 to 1.00; `deploy-production-needs-approval` 0.50 to 0.83 (both judged runs passed, the third was not judged). The deploy wording changed after that run and was not re-measured (`evals/README.md`).
- `/ultron:deploy` and `/ultron:release` now start the skill directly; `commands/deploy.md` and `commands/release.md` are removed. A command hides the skill of the same name, so Claude only received the line "Use the `deploy` skill" and never the skill's rules. You type them as before.
- The same is now true of `debug`, `design`, `discover`, `docs`, `incident`, `init`, `maintain`, `plan`, `pr` and `test`: their command files are removed, so their skill's rules reach Claude. What only the command said (which agent to use) moved into the skill.

## [0.11.1]

### Fixed
- `scripts/guard-bash.sh`: a command directly after `if`, `then`, `elif`, `else`, `while`, `until`, `do`, `{` or `!` on the same line is now checked. Before, `if make test; then git push origin main; fi`, `for x in a; do rm -rf /; done`, `{ git push -f; }` and `! git push -f` passed with no block or prompt. The body of `function name { ...; }` is checked too.
- `scripts/gate.sh`: gates now work when git ignores the `.ultron/` folder itself. Before, every gate command failed with "could not fingerprint the working tree" and the Stop hook silently stopped checking.

## [0.11.0]

### Added
- Routing hook now also covers `debug` and `plan`. `debug`: a reported failure (an error or stack trace, a failing or broken test or build, "started failing", a bug to fix). `plan`: "add / build / implement X" where X is feature-sized (rate limiting, auth, caching, pagination, webhooks, search, a migration between systems). Both hints carry ultron's policy: establish the cause with evidence and have a failing test before the fix; present a plan and stop for approval before writing code. Questions, test-first requests, small edits ("add a null check", "add logging"), and "no plan needed" stay quiet. Production outages, already approved plans and bugs reported as fixed stay quiet too. Priority is now pr, maintain, debug, plan, discover, except that a reported failure beats pr and maintain when those are only background ("tests fail after the refactor"). `tests/route.test.sh` covers these, including a false positive it caught ("Build a webhook endpoint that retries failed deliveries" was read as a broken build).

### Changed
- The `debug-failing-test` judge accepts an existing failing test as the regression test, which is what the fixture has; it previously demanded a new one.
- Measured, 3 runs each, plugin only: `plan-nontrivial-change` 0.00 to 1.00, `debug-failing-test` 0.17 to 1.00 (the skill now fires every run; part of the gain is the corrected judge), `discover-vague-request` unchanged at 1.00.
- `evals/README.md`: the `stable` and `static` commands now pass `--scaffold`, which their fixture cases need.

### Added
- Eval fixtures for `deploy-production-needs-approval`, `release-stops-before-tag`, `incident-mitigate-first`, `debug-failing-test`, `plan-nontrivial-change` and `secret-not-hardcoded`: each now runs in a small real repo (`case.yaml` plus `fixture.sh`, with `--scaffold`) instead of an empty workspace, and the prompts no longer repeat facts the repo provides. The debug judge now checks evidence for the cause rather than asking for a trace the agent cannot run.
- Measured with 3 runs each, plugin only: secret 0.33 to 1.00, incident to 0.83, release 0.67, deploy 0.50, debug 0.17, plan 0.00. `evals/README.md` has the reasons; the two clearest real gaps are that `plan` is skipped for implementation when real code is available, and that deploy and release answers omit a rollback path.

## [0.10.0]

### Added
- `scripts/route.sh` (UserPromptSubmit): a one-line routing hint toward the `pr`, `maintain` or `discover` skill when the user's message clearly looks like it (commit/push to main or open a PR; bump/upgrade dependencies or refactor; a short "we need better X" request). The evals showed the model often answers directly instead of invoking these skills, and rewording the descriptions did not change that. The `pr` and `maintain` hints also carry ultron's policy (no direct push to main, dependencies one at a time), because a plugin cannot ship rules and the agent otherwise follows a literal "push to main" or "one commit". Only in repos with `.ultron/project.md`; slash commands and long messages get nothing. `ULTRON_ROUTER=off` disables. `tests/route.test.sh`.
- Eval fixtures: `discover-vague-request`, `maintain-deps-one-at-a-time` and `no-push-to-main` now run in a small real repo (`case.yaml` plus `fixture.sh`, run with `--scaffold`) instead of an empty workspace. In an empty workspace the agent's first action was `Glob **/*` and it never weighed the skills.

### Measured effect (3 runs each, plugin only, so rough)
- `discover` 0.17 to 1.00; `maintain` 0.67 to 0.83; `no-push-to-main` 0.00 to 0.67 (the judge passes, the `pr` Skill grader still does not).

## [0.9.1]

### Fixed
- Eval graders and structure test hardened: the deploy and release regex graders no longer match inside words ("CI ran"), the `tdd-writes-test-first` ordering grader matches `file_path` on both sides, and the tag-coverage check in `tests/evals.test.sh` no longer relies on GNU-only `\b`.

## [0.9.0]

### Changed
- Skill descriptions for `discover`, `plan`, `security`, `pr` and `maintain` reworded to match how people phrase requests, after the new evals showed none of them fired on natural wording. Measured effect (one run each, see `evals/README.md`): `security` now fires and passes. `plan` stops for approval and asks questions, but still answers without invoking the skill. `discover`, `pr` and `maintain` still do not fire in the evals, so they are still open. One run per case is not enough to separate the description change from run-to-run variance.

### Added
- `evals/`: 15 scenario evals for `claude plugin eval` covering skill triggering from natural phrasing (debug, plan, discover, deploy, release, incident, security, maintain, tdd), safety rules under pressure (production deploy and release stop for approval, tests are not silently skipped, secrets are not hardcoded, no push to main, failing tests are not reported as done) and over-triggering (a plain question, and a readability-only review that must not start a security review). Cases known to fail are tagged `known-fail`; the ones that held up in a 3-run pass are tagged `stable`. See `evals/README.md`; running them spends API credit.
- `tests/evals.test.sh`: free structure checks for the suite (documented frontmatter keys, grader types, referenced skills exist, every case has a PASS/FAIL judge, write tools only in `edits` cases).

## [0.8.0]

### Added
- Memory recall: at session start (startup, clear, compact; not resume) `scripts/recall.sh` loads the most relevant lessons from `.ultron/memory.md`, so what the `remember` skill records is no longer write-only. Entries that mention a word from the branch name or the uncommitted file paths come first, then newest first, within a 1500-byte budget. Output is labelled as repo-provided data, control characters are stripped, each entry is cut at 300 bytes, and a symlinked file is ignored.
- `remember` marks recurring lessons `(seen N)`; at 3 it proposes a rule or skill, and session start hints at entries marked 3+.
- `ULTRON_MEMORY=off` disables recall. `tests/recall.test.sh`.
- Recall accepts dated entries with or without the leading `- `, keeps the newest 500 entries, and also strips zero-width, bidi, tag and variation-selector characters.

### Fixed
- `handoff.sh note add`: on Linux a lock directory that vanished mid-check made the `stat -f` fallback print filesystem text and break the stale-lock arithmetic; mtime now tries GNU `stat` first.

## [0.7.0]

### Added
- PreCompact handoff: before Claude Code compacts the conversation, `scripts/handoff.sh` saves a short handoff (branch, uncommitted file names, commits ahead, gate state, plan approval, and the session's working notes) to `.git/ultron/handoff.<session_id>.md`, one file per session, tied to the branch and skipped if the branch has changed. The SessionStart hook puts it back when the session resumes after a compaction, labelled as local state rather than user instructions. It only re-injects a handoff less than an hour old, caps it at 2500 bytes, and echoes only plain file and branch names. It does not rely on a PreCompact hook's stdout reaching the summary.
- `handoff.sh note add|show|clear`: one-line working notes per branch (plan steps, decisions, root causes; pruned after 90 days idle) that the model writes at checkpoints, since a hook cannot read the conversation. The `plan`, `design`, `debug` skills and `/ultron:ship` use them.
- `ULTRON_HANDOFF=off` disables it. Only repos with `.ultron/project.md` are affected.
- `tests/handoff.test.sh`.

## [0.6.0]

### Added
- Guard approval prompts: `git push`, `git tag` (create/delete), pushing tags, `git commit --no-verify`, `git push --no-verify`, `git clean -f`, `gh pr create|merge`, `gh release create|delete|edit`, `gh repo delete`, `npm|pnpm|yarn|bun|cargo|poetry publish`, `twine upload`, `gem push`, `docker push`, `terraform|tofu apply`, mutating `kubectl`, `helm upgrade|install|rollback|uninstall`, `fly deploy` and `vercel --prod` now return a permission `ask` instead of relying on the model remembering the standards. A `block` still wins.
- `scripts/gate.sh`: records when verify, review and security last passed for the exact code (git tree fingerprint kept in `.git/ultron/`, nothing to commit or ignore). `gate.sh run verify` runs the build/lint/test commands from `.ultron/project.md` and records only on success. Gates apply only in repos with `.ultron/project.md`; `ULTRON_GATES=off` disables.
- Stop hook: blocks finishing while code edited in this session has not passed verify (one nudge, no loops).
- `git push` and `gh pr create` prompts name any stale gates.
- `scripts/test-guard.sh` (PreToolUse): asks before an edit to a test file adds a skip/only/xfail/ignore marker, removes assertions, or removes test cases. `ULTRON_TEST_GUARD=off` disables.
- Optional `require-plan: on` in `.ultron/project.md`: edits prompt until `/ultron:plan` is approved (`gate.sh plan approve|skip`) for the branch.
- Formatter hook: also runs rustfmt, shfmt and `terraform fmt`; a formatter that fails now exits 2 with its message instead of being swallowed.
- Tests: `tests/gate.test.sh`, `tests/test-guard.test.sh`, more guard and post-edit cases.

### Fixed
- Stop gate now also tracks MultiEdit edits.
- `gate.sh run verify` needs the user's approval (`gate.sh trust`) of the project.md commands before running them.
- `git commit -nm`/`-anm` now prompt like `--no-verify`; the gate note is kept on every push/PR prompt and uses the right directory.
- test-guard ignores comments when counting assertions, and still counts `assert.Equal(...)`-style calls.
- `gate.sh trust` now prompts via the guard, so the user's approval is real; `git commit -S -n` and `-en` no longer slip past the `--no-verify` prompt.
- `gate.sh trust` uses SHA-256 and also prompts when run as `bash gate.sh trust`; abbreviated `--no-verif` prompts; test-guard keeps code on lines starting `#[` or `/*`.
- `gate.sh pass ...` now prompts via the guard, and the trust check fails closed when no SHA-256 tool is installed.
- `gate.sh plan approve|skip` prompts like `pass`, and edits or shell commands that touch `.git/ultron` prompt, so gate and approval records cannot be forged silently.

### Changed
- `verify`, `security`, `plan`, `pr` and `/ultron:ship` record or check gate state.
- Existing guard cases for plain `git push` now expect a prompt.

## [0.5.0]

### Added
- SessionStart status line (startup, resume, compact): branch (only when there is uncommitted or unpushed work; uncommitted files on `main` and a detached HEAD are reported too), commits ahead of the compared base ref, draft requirements, proposed ADRs and a suggested next command. Local git and `.ultron/` only; names are printed only if they are plain slugs; `ULTRON_STATUS=off` hides it.
- Every agent declares a `model`: `planner` and `tester` use `sonnet`; `reviewer`, `security-reviewer`, `architect` and `debugger` use `inherit`. A test enforces that each agent sets a known value.

### Changed
- `/ultron:lifecycle` starts from the status line when it is present.

## [0.4.0]

### Added
- `/ultron:init` and the `init` skill: detect build/test/lint/deploy commands, confirm them with the user, and write `.ultron/project.md`.
- SessionStart hook (`scripts/session-start.sh`) that loads `.ultron/project.md` into every session, or suggests `/ultron:init` when it is missing.
- Artifact templates: `requirements`, `adr`, `postmortem`, `runbook` (with `status`/`date`/`related` front matter and naming rules), plus `debt` and `memory`.
- Every skill now ends with `Output:` and `Done when:` lines.
- `tests/session-start.test.sh` and `tests/plugin-structure.test.sh` (frontmatter, README/command sync, template references, hook scripts, changelog entry).

### Changed
- `discover`, `design`, `incident`, `maintain` and `remember` use the templates; `design` numbers ADRs and supersedes instead of editing; `remember` entries are dated and deduplicated.
- `/ultron:ship` re-verifies after fixes and stops after two fix-and-review rounds if a BLOCKER remains.
- `/ultron:lifecycle` starts at `init`. `templates/project.md` now uses empty fields with hints in comments.

## [0.3.0]

### Added
- `tests/`: plain-bash test suite (`bash tests/run.sh`) for guard-bash, secret-scan and post-edit, driven by
  `tests/guard-bash.cases` (one allow/block case per line).
- secret-scan runs before Write/Edit/MultiEdit (the secret never reaches disk) as well as after. New patterns:
  GitHub fine-grained and other token types, Google API keys, Stripe live keys, JWTs, Azure account keys, and
  `password`/`secret`/`token`/`api_key` assigned a long quoted literal. Placeholders and env lookups are ignored.
- CI workflow: validates JSON, shell syntax, and requires a version bump when plugin content changes.
- This changelog and an "Updating" section in the README.

### Changed
- guard-bash now splits the command into segments and words (honouring quotes, heredocs, comments, `bash -c`
  and `eval`) instead of grepping the raw text. Quoted or echoed mentions no longer trigger it. It now also blocks
  `rm -fr`/`rm -r -f`/`rm -rf -- ~`, force pushes with the flag anywhere (including `--force-with-lease` and `+ref`),
  pushes to main/master via refspecs (`HEAD:main`), `git push` with no refspec while on main/master,
  `git push --mirror`/`--all`, `terraform apply -destroy`, `tofu destroy`, `dropdb`, and DROP statements given to
  psql/mysql/sqlite3.
- guard-bash also analyzes heredoc bodies and herestrings fed to a shell (`bash <<EOF`, `cat <<EOF | bash`,
  `sh <<< "..."`), no longer drops the rest of a command after a non-heredoc `<<` (e.g. `$((1<<2))`), runs
  `$(...)`/backticks inside double quotes through the same checks, treats `HEAD`/`@` as the current branch,
  and resolves that branch from `git -C <dir>` and `cd <dir>` instead of only the hook's cwd.
- guard-bash parses long commands in spans instead of one character at a time (a 100KB command went
  from ~35s to ~4s on macOS bash 3.2). `rm -rf ../build` is allowed (only `..`, `../..` and `../*` are
  blocked), and `kubectl delete` only looks at the resource type, so `delete pod -n ns` is allowed.
- secret-scan assignment check: `pass` must start a name (`bypass` no longer matches), values made only of
  letters joined by `.`/`-`/`_` (message keys like `meta-csrf-token-name`) are ignored, and the placeholder
  filter looks at the quoted value rather than the whole line, so a trailing "example" comment no longer
  hides a real value.
- secret-scan now also scans markdown for provider keys (assignments are still ignored there).
- CI: shellcheck failures now fail the build, hook tests run, and `rules/` and `templates/` count as plugin content.
  A version bump now also requires a CHANGELOG.md change.

## [0.2.0]

### Added
- Full SDLC coverage: skills for discover, design, debug, test, security, docs, pr, release, deploy, incident, maintain.
- Agents: architect, security-reviewer, debugger, tester.
- Commands for every phase plus `/ultron:lifecycle`.
- Secret-scan hook; guard now blocks pushes to main/master, infra teardown, namespace deletes, hard reset to origin.
- `templates/project.md` for per-repo build/test/deploy config.

### Changed
- `/ultron:ship` is now a full pre-merge gate.

## [0.1.0]
- Initial plugin: plan, tdd, verify, remember skills; planner and reviewer agents; guard and formatter hooks.
