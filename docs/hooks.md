# Hooks and guardrails

Hooks are scripts that Claude Code runs at set moments, such as before a shell command. Unlike skills, they do not depend on Claude choosing to follow them. This page lists what each one does and where it stops.

- [At a glance](#at-a-glance)
- [Shell command guard](#shell-command-guard)
- [Secret scan](#secret-scan)
- [Test guard](#test-guard)
- [Gates: verify, review and security](#gates-verify-review-and-security)
- [Plan requirement](#plan-requirement)
- [Formatter](#formatter)
- [Fast checks](#fast-checks)
- [Session start](#session-start)
- [Memory](#memory)
- [Routing hints](#routing-hints)
- [Handoff across compaction](#handoff-across-compaction)
- [Limits](#limits)

## At a glance

A hook can **block** an action, **prompt** you to allow it, or **add** text to Claude's context. Added text goes to Claude, so you will not normally see it.

| Hook | Runs | Effect | Needs `.ultron/project.md` |
|---|---|---|---|
| Shell command guard | Before a Bash command | Blocks or prompts | No |
| Secret scan | Before and after a file edit | Blocks; after an edit, reports to Claude | No |
| Test guard | Before a file edit | Prompts | No |
| [Gate record protection](#gates-verify-review-and-security) | Before a file edit | Prompts | No |
| Plan requirement | Before a file edit | Prompts | Yes, with `require-plan: on` |
| Formatter | After a file edit | Changes the file; reports errors to Claude | No |
| Fast checks | After a file edit | Reports failures to Claude | Yes, with `lint-fast` or `typecheck` |
| Gate check | When Claude finishes | Sends Claude back once | Yes |
| Session start | On start, resume, clear and compact | Adds | In part |
| Memory | On start, clear and compact | Adds | No, needs `.ultron/memory.md` |
| Routing hints | When you send a message | Adds | Yes |
| Handoff | Before compaction, restored after | Adds | Yes |

"File edit" means Claude's Edit, Write and MultiEdit tools. Every hook needs `jq`; without it, session start only [warns you](#limits). [Configuration](configuration.md#environment-variables) lists the variables that turn hooks off.

## Shell command guard

Script: [`guard-bash.sh`](../scripts/guard-bash.sh)

### Blocked

When the guard recognises one of these, Claude cannot run it. If you want it to happen, run it yourself in a terminal. [Limits](#limits) lists some forms it does not recognise.

| Kind | Examples |
|---|---|
| Recursive delete of root, home, a parent directory, or a system directory itself (not paths inside it) | `rm -rf /`, `rm -rf ~`, `rm -rf ..`, `rm -rf /usr` |
| Force push to any branch | `git push -f`, `--force-with-lease`, `git push origin +branch` |
| Pushing to `main` or `master` | `git push origin main`, `git push origin HEAD:main`, or a bare `git push` while on `main` |
| Pushing everything | `git push --all`, `git push --mirror` |
| Hard reset to `origin` or `upstream` | `git reset --hard origin/main` |
| Tearing down infrastructure | `terraform destroy`, `terraform apply -destroy` (also `tofu`, `terragrunt`), `kubectl delete namespace` (also `oc`) |
| Dropping a table, database or schema | `DROP` passed as an argument or piped to `psql`, `mysql`, `mariadb` or `sqlite3`; any `dropdb` |
| Running a download directly | `curl ... \| sh`, `bash -c "$(curl ...)"` (also `wget`) |

### Prompts you

| Kind | Commands |
|---|---|
| Git | Any other `git push`, creating or deleting a tag, `git commit --no-verify`, `git clean -f` |
| Pull requests | `gh pr create`, `merge`, `review`, `comment`, `close`, `reopen`, `edit`, `ready`, `lock`, `unlock`, `revert` or `update-branch` |
| Issues | `gh issue create`, `comment`, `close`, `reopen`, `edit`, `delete`, `lock`, `unlock`, `pin`, `unpin`, `transfer` or `develop`; `gh issue artifact create`, `edit` or `delete` |
| GitHub API | `gh api` when it would write: any method other than `GET` or `HEAD`, or fields or `--input` with no method (`gh` then uses `POST`). `gh api graphql` with a mutation, or with a query the guard cannot read, such as one from a file, variable or `$(...)`. A method override header |
| Other GitHub CLI | `gh release create`, `edit` or `delete`, `gh repo delete` |
| Destructive SQL | With `psql`, `mysql`, `mariadb` or `sqlite3`: dropping a column (with or without the word `COLUMN`), constraint, index, view or anything else not [blocked](#blocked); `TRUNCATE`; `DELETE` or `UPDATE` with no `WHERE`, or with one that starts with `TRUE` or a number, such as `WHERE 1=1` |
| Publishing | `publish` with `npm`, `pnpm`, `yarn`, `bun`, `cargo` or `poetry`; `twine upload`, `gem push`, `docker push` |
| Deploying | `terraform apply` (also `tofu`, `terragrunt`); `kubectl apply`, `rollout`, `replace`, `patch` or `scale` (also `oc`); `helm upgrade`, `install`, `rollback` or `uninstall`; `fly deploy`; `vercel` or `netlify` with `--prod` |
| ultron's own records | `gate.sh trust`, `gate.sh pass`, `gate.sh plan approve` or `skip`, and commands that mention the `ultron` folder of a git directory. For `trust`, the prompt lists the commands you are approving, or warns you if the id given does not match them |

The SQL can be an argument, piped in, a here-string or a heredoc. A `DROP TABLE` in a heredoc prompts; as an argument, piped in or in a here-string it is blocked. For the prompts, words inside SQL strings, comments and quoted names do not count, nor does the body of a `CREATE FUNCTION` or a plain `EXPLAIN`. The older block on `DROP TABLE`, `DATABASE` and `SCHEMA` is a plain text match, so it also fires on those words inside a string.

Reads stay silent, such as `gh pr view`, `gh pr diff`, `gh pr checks`, `gh api` with `GET` (`--paginate` included), GraphQL queries, `SELECT`, and `DELETE` or `UPDATE` with a real `WHERE`. These prompts are a second layer: the `review-pr` and `migrate` skills still ask for your approval themselves.

Deploys through `npm run`, `make` or a script are not recognised. See [Limits](#limits).

In a repo with `.ultron/project.md`, the prompts for `git push` and `gh pr create` also say if verify or review is missing or out of date.

The guard splits a command into its parts and checks each one, so text that is only quoted, echoed or commented out does not normally trigger it. It does look inside `bash -c`, `eval` and `$(...)`. For many more examples, see [`tests/guard-bash.cases`](../tests/guard-bash.cases).

## Secret scan

Script: [`secret-scan.sh`](../scripts/secret-scan.sh)

Blocks an edit when the new content contains:

- A known credential format: AWS access key IDs, private keys, GitHub, Slack and Google API tokens, live Stripe keys, long keys starting `sk-`, JSON Web Tokens and Azure account keys.
- A quoted value of 12 or more characters, without spaces, assigned to a name ending in `password`, `secret`, `token`, `api_key` or similar. Obvious placeholders and environment lookups are ignored.

It scans the saved file again after the edit. By then the file is on disk, so this second scan tells Claude to remove the secret rather than preventing the write. It reads the whole file, so a match that was already there is reported on every edit.

Unless a value matches a known format, the scan misses:

- unquoted values, such as `API_KEY=abc123...` in a `.env` file
- other names, such as `SECRET_KEY`, `private_key` or `passphrase`
- values made only of letters joined by `.`, `-` or `_`

Markdown and `.rst` files are checked for known formats only. Files ending in `.example`, `.sample`, `.lock` or `.lockb` are skipped.

## Test guard

Script: [`test-guard.sh`](../scripts/test-guard.sh)

Prompts you when an edit to an existing test file removes test cases or removes assertions, or when any test file edit adds a marker such as `.skip`, `.only`, `xit`, `@pytest.mark.xfail`, `t.Skip` or `#[ignore]`. It recognises test files by path and name, for example `tests/`, `*.test.*`, `*_test.*` and `test_*.*`.

It counts patterns and does not understand the code. It misses some markers, such as `#[ignore = "reason"]`. It will not notice an assertion that was changed to something weaker, and it may prompt for a legitimate cleanup.

## Gates: verify, review and security

Script: [`gate.sh`](../scripts/gate.sh)

A gate records that a check passed **for the exact code in your working tree**. If any file changes afterwards, the gate becomes stale. Committing the same code does not make it stale. Files in `.ultron/` and files ignored by git do not count, so make sure build output is ignored.

| Gate | How it is recorded |
|---|---|
| verify | `gate.sh run verify` runs the `build`, `lint` and `test` commands from `.ultron/project.md`, and records a pass only if all succeed |
| review | `gate.sh pass review`, after `/ultron:ship` ends with no open BLOCKER |
| security | `gate.sh pass security`, after a security review with no open BLOCKER |

Review and security are statements by Claude that the review was clean. The script cannot check them, which is why recording one prompts you. Editing any file inside a git directory prompts too, because the records are kept there. A project with no runnable commands can record verify by hand with a note, which also prompts.

**When Claude finishes**, the hook checks whether Claude edited code in this session and verify is not current. If so, it sends Claude back once to run the checks. If Claude then finishes anyway, it is allowed to. Editing only Markdown or `.ultron/` files does not trigger this by itself, but if code was edited earlier in the session, a later Markdown edit makes verify stale and does.

**When Claude pushes or opens a pull request**, the prompt names verify and review if they are not current. It does not prevent the push, and it does not mention the security gate.

**Before your commands run for the first time**, you must approve them (`gate.sh trust`). They run with your privileges, and in a cloned repo someone else wrote them. The approval is kept per clone or worktree and is needed again if the commands change. The same approval covers the [fast checks](#fast-checks), if you use them.

To see the state, ask Claude to "show the ultron gate status". The script is part of the plugin, not on your `PATH`; [Troubleshooting](troubleshooting.md#run-gatesh-yourself) shows how to run it directly.

## Plan requirement

Off by default. With [`require-plan: on`](configuration.md#require-plan), each code edit prompts you until a plan is approved for the current branch. Markdown and `.ultron/` files are exempt.

The approval belongs to the branch and does not expire. A second, unrelated change on the same branch will not prompt again.

## Formatter

Script: [`post-edit.sh`](../scripts/post-edit.sh)

After an edit, formats the file if the tool is on your `PATH`:

| Files | Tool |
|---|---|
| `.js` `.jsx` `.ts` `.tsx` `.json` `.md` | `prettier` |
| `.py` | `ruff format` |
| `.go` | `gofmt` |
| `.rs` | `rustfmt` |
| `.sh` | `shfmt` |
| `.tf` `.tfvars` | `terraform fmt` |

If the tool is missing, nothing happens. If it fails, Claude sees the error, which usually means a syntax error in the file.

It formats the whole file and does not check whether your project uses that tool. It also does not look in `node_modules/.bin`, so a copy of prettier installed only in the project is not used.

Formatters run without asking you. Prettier loads the repo's own config, which can contain code, so think twice before editing files in a repo you do not trust with a global prettier installed.

## Fast checks

Script: [`gate.sh`](../scripts/gate.sh), called by `post-edit.sh` once the formatter is done

Off until you fill in `lint-fast` or `typecheck` in [`.ultron/project.md`](configuration.md#fast-checks). After each edit, the commands run from the repo root. If one fails, Claude sees the start of its output (at most 40 lines or 3,000 bytes) and can fix the problem straight away. The edit itself is not undone. If both pass, nothing is added.

**They need your approval first**, through the same `gate.sh trust` prompt as the [verify commands](#gates-verify-review-and-security), because they run by themselves with your privileges. Until then nothing runs, and Claude is told once per session to show you the commands. Changing any approved command, including `build`, `lint` or `test`, stops the fast checks until you approve again. Read the list in the prompt, not the file: when a field appears twice, the first one counts, even inside a comment. The approval covers the command text only: with `npm run lint:fast`, a later change to that script in `package.json` is not noticed.

A command that takes longer than 30 seconds is stopped and reported as not finished. Anything it left running in the background is stopped too, unless it moved itself to its own process group.

They are skipped for Markdown, `.rst` and `.ultron/` files, and files ignored by git. For a file in another repo or worktree, that one's config and approval apply. If the formatter fails, its error is reported and the checks do not run. They do not replace verify: a passing fast check records nothing.

## Session start

Script: [`session-start.sh`](../scripts/session-start.sh)

Adds the following for Claude at the start of a session in a git repository:

- **Your project config** from `.ultron/project.md`, without empty fields and comments, up to 3,000 bytes. If the file is missing or not filled in, a new session gets a suggestion to run `/ultron:init` instead.
- **A status line** when there is something to report: branch, uncommitted files, commits ahead, draft requirements, proposed ADRs and a suggested next command. It is not added after `/clear`. It uses only local git data and does not fetch.
- **Lessons** and the **handoff**, described below.

## Memory

Script: [`recall.sh`](../scripts/recall.sh)

Adds lessons from `.ultron/memory.md`, up to 1,500 bytes. Lessons that mention a word from your branch name or uncommitted file paths come first, then the newest. Each lesson is cut at 300 bytes. Only lines starting with a date, such as `- 2026-03-02: ...`, are loaded.

When a lesson is marked `(seen 3)` or higher, Claude is asked to suggest turning it into a rule or skill.

## Routing hints

Script: [`route.sh`](../scripts/route.sh)

When your message clearly matches one of these patterns, a short hint tells Claude which skill fits:

| Your message looks like | Skill |
|---|---|
| "review PR 42", "review Sam's PR" | `review-pr` |
| "push this to main", "open a PR" | `pr` |
| "rename the email column in our Postgres database" | `migrate` |
| "bump all dependencies", "refactor the parser" | `maintain` |
| "the login test is failing" | `debug` |
| "add rate limiting to the API" | `plan` |
| "we need better search" | `discover` |

This is keyword matching on the first 600 characters. It never blocks or changes your message, and Claude can ignore it. Saying "no plan needed" suppresses the plan hint. There are no hints for deploys or releases. Production outages get either no hint or the `debug` one, which looks for the cause before restoring service. For these, use `/ultron:deploy`, `/ultron:release` or `/ultron:incident` directly.

## Handoff across compaction

Script: [`handoff.sh`](../scripts/handoff.sh)

When a conversation gets long, Claude Code compacts it into a summary, and details can be lost. Just before that happens, ultron saves the branch, uncommitted files, gate state, plan approval and any notes Claude made about plan steps and decisions. After compaction it puts them back.

A handoff is restored only in the same session, on the same branch, within an hour. Up to 30 notes are kept per branch, of which the newest 15 at most are restored. A branch's notes are removed after 90 days without use.

## Limits

The guardrails catch common mistakes. They will not stop someone, or a model, that is trying to get around them. For real protection use branch protection, limited credentials and Claude Code's own permission settings.

In particular:

- **Scripts and indirection get past the shell guard.** It reads the command text and does not expand variables. `npm run deploy`, `make deploy` and `./deploy.sh` run with no prompt, as does an alias, or a script that calls `git push -f`. `git push origin $BRANCH` still prompts, but is not blocked when `$BRANCH` is `main`.
- **Some launchers hide the command they start.** `npx vercel --prod`, `python -m twine upload` and `xargs git push` do not prompt. Others, such as `sudo`, `env` and `timeout`, are seen through.
- **Only some ways of running a download are blocked.** `sh <(curl ...)`, `source <(curl ...)` and `curl ... | python3` run with no block or prompt.
- **Options before the subcommand can hide it.** `helm -n prod upgrade app` and `npm --prefix app publish` do not prompt.
- **SQL that is not in the command text is not read**: files (`psql -f drop.sql`, `psql < drop.sql`, `cat drop.sql | psql`, `sqlite3 db ".read drop.sql"`), shell variables (`psql -c "$SQL"`), dynamic SQL inside a string (`EXECUTE 'DROP ...'`), migration tools and scripts.
- **Only `psql`, `mysql`, `mariadb` and `sqlite3` are checked for SQL, and only when run directly.** `docker exec db psql ...`, `kubectl exec`, `ssh`, `mongosh` (apart from `DROP`), `pgcli` and other clients do not prompt. Nor is SQL printed by a loop or a `{ ...; }` group and piped in, SQL built by `awk`, SQL from `<(...)`, or anything after a backtick substitution. `MERGE ... THEN DELETE` and `CREATE OR REPLACE TABLE` do not prompt.
- **Some harmless SQL prompts.** A trigger or procedure body with several statements can, because only its first one is recognised as part of the definition.
- **A `WHERE` is not judged beyond its first word.** `DELETE FROM users WHERE id > 0` runs with no prompt.
- **Commands inside an unquoted heredoc are not read.** In `cat <<EOF`, the shell runs a `$(...)` in the body; the guard does not look at it.
- **A `$(...)` can still hide some commands.** The guard does not know what it prints, so `git $(echo push) origin main` and `$(brew --prefix)/bin/timeout 5 git push` run with no prompt. Behind a program it does not know, such as `docker exec $(...)`, it only reads the text after each `)` by itself.
- **Only `main` and `master` are protected.** If your default branch has another name, a push to it prompts like any other.
- **Only the listed commands are covered.** For example, `git merge`, `git reset --hard` without a remote, `rm -rf .`, `kubectl delete deployment`, `kubectl delete namespace/foo` (with a slash), most cloud CLIs, and `gh` commands that write to something other than a pull request, issue or release (`gh run rerun`, `gh workflow run`, `gh label`, `gh secret set`) run without an ultron prompt. Nor do `gh` aliases and extensions, `curl` calls to the GitHub API, or `gh api` with its flags in a variable or after a backtick substitution.
- **File hooks only see Claude's edit tools.** If Claude changes a file with a shell command such as `sed -i`, the secret scan, test guard, plan requirement, formatter, fast checks and gate check do not run for it.
- **Prompts depend on Claude Code.** Blocks and prompts are requests to Claude Code, and your permission mode affects how prompts are handled, especially when nobody is there to answer.
- **A work tree with no `.git` entry is not supported**, such as one set only through `core.worktree` (unless `GIT_DIR` is set). The gates do nothing there, and `gate.sh` says it is not in a git repository.
- **Without `jq` every hook is off.** You see one warning when a session starts, resumes or is cleared, and Claude is told too (after a compaction, only Claude is reminded). Nothing is repeated on later tool calls.
