# ultron

A personal layer on top of Claude Code covering the full SDLC.

| Phase | Command | Skill / agent |
|---|---|---|
| Setup | /ultron:init | init (detects commands, writes .ultron/project.md) |
| Requirements | /ultron:discover | discover |
| Design | /ultron:design | design, architect |
| Planning | /ultron:plan | plan, planner |
| Implementation | (auto) | tdd, post-edit formatter |
| Testing | /ultron:test | test, tester |
| Debugging | /ultron:debug | debug, debugger |
| Security | /ultron:secure | security, security-reviewer |
| Docs | /ultron:docs | docs |
| Pre-merge gate | /ultron:ship | verify + tester + security + docs + reviewer + remember |
| Commit / PR | /ultron:pr | pr (never merges) |
| Release | /ultron:release | release |
| Deploy | /ultron:deploy | deploy (approval required) |
| Operate | /ultron:incident | incident, postmortems |
| Maintain | /ultron:maintain | maintain |
| Where am I? | /ultron:lifecycle | |

## Agents and models
| Agent | Model | Why |
|---|---|---|
| planner, tester | sonnet | mostly reading code and running commands |
| reviewer, security-reviewer, architect, debugger | inherit | judgment-heavy: follow the session's model |

Override per run with `CLAUDE_CODE_SUBAGENT_MODEL`, or fork the repo and edit the `model:` line in `agents/*.md`.

## Install
In Claude Code:

    /plugin marketplace add Nchandra679/ultron
    /plugin install ultron@ultron

Optional but recommended: the always-on rules (plugins can't ship rules):

    git clone https://github.com/Nchandra679/ultron.git
    cd ultron && ./install.sh    # copies rules to ~/.claude/rules/ultron

Requires `jq` for the hooks. Formatter hook uses prettier/ruff/gofmt if installed.

## Updating
    /plugin marketplace update ultron
    /plugin update ultron@ultron

Then restart Claude Code (plugins load at session start). Rules are not part of the plugin:
`git pull` your clone and re-run `./install.sh` to refresh them. See CHANGELOG.md for what changed.
Local edits inside the installed plugin copy are overwritten on update; fork the repo to customize.

## Contributing / releasing
Any change to skills, agents, commands, hooks, or scripts must bump `version` in
`.claude-plugin/plugin.json` and add a CHANGELOG entry. CI enforces the bump on pull requests.
Tag releases as `v<version>`.

## Per-repo setup
Run `/ultron:init`. It detects build/test/lint/deploy commands from your repo, asks you to confirm them,
and writes `.ultron/project.md` (from `templates/project.md`). That file is loaded into every session
automatically (SessionStart hook), so keep it short and free of secrets.

Artifacts are written to `.ultron/` from the templates in `templates/`:

| Path | Written by | Naming |
|---|---|---|
| `requirements/<slug>.md` | discover | short hyphenated slug, `status: draft` then `approved` |
| `adr/NNNN-<slug>.md` | design | next free 4-digit number; supersede, don't edit history |
| `postmortems/YYYY-MM-DD-<slug>.md` | incident | date of the incident |
| `runbooks/<slug>.md` | incident | one per recurring failure |
| `debt.md`, `memory.md` | maintain, remember | single files |

Files link to each other through the `related:` front matter. Suggested git policy: commit all of `.ultron/`
except `memory.md` (`/ultron:init` offers to add that to `.gitignore`).

## Hooks
- guard-bash: blocks destructive commands (recursive delete of root/home/system dirs, any force push,
  push to main/master including `HEAD:main` and a bare `git push` while on main, `--mirror`/`--all`,
  hard reset to a remote ref, namespace delete, terraform/tofu destroy, DROP via psql/mysql/sqlite3,
  piping curl/wget to a shell). It splits the command into segments and words, so text that is only
  quoted, echoed, in a heredoc or in a comment does not trigger it, and it looks inside `bash -c` and `eval`.
  It is a safety net, not a security boundary: variables, aliases and scripts can still get around it.
- session-start: loads `.ultron/project.md` into the session (empty lines stripped, capped at 3000 bytes);
  suggests `/ultron:init` (on startup only) when the file is missing or still the empty template
- post-edit: runs prettier/ruff/gofmt if installed
- secret-scan: blocks writes that contain likely secrets (cloud/provider keys, private keys, JWTs,
  `password = "..."` style assignments). It runs before the write and again on the saved file.
  Placeholders such as `YOUR_KEY` and env lookups are ignored.
- guard-bash also prompts (does not block) before push, PR create/merge, tag, publish, deploy and `--no-verify`
  commands; the prompt lists stale gates.
- gate.sh: gate state per exact code version (verify, review, security) in `.git/ultron/`, plus the Stop hook
  that blocks finishing while edited code is unverified. `gate.sh status` shows it; `gate.sh run verify`
  runs the build/lint/test commands from `.ultron/project.md`. Active only in repos with that file.
- route: a one-line hint toward the `pr`, `maintain`, `debug`, `plan` or `discover` skill when the message clearly
  looks like one (keyword match; `ULTRON_ROUTER=off` disables). Only in repos with `.ultron/project.md`.
- recall: at session start, loads the most relevant and recent lessons from `.ultron/memory.md` (1500 bytes; entries
  matching the branch or changed files first). `ULTRON_MEMORY=off` disables.
- handoff: before a context compaction, saves branch, uncommitted files, gate state, plan approval and the session's
  `handoff.sh note` lines to `.git/ultron/handoff.<session_id>.md` (per session and branch); session-start restores them afterwards (`ULTRON_HANDOFF=off` disables).
- test-guard: asks before a test file edit adds a skip/only/xfail marker or removes assertions or test cases.
- optional `require-plan: on` in `.ultron/project.md`: edits prompt until a plan is approved for the branch.
Set HARNESS_HOOK_PROFILE=off to disable hooks; ULTRON_GATES=off, ULTRON_TEST_GUARD=off disable one each.

## Tests
    bash tests/run.sh    # needs jq; CI runs it too

`evals/` holds 15 scenario evals for the skills, run with `claude plugin eval` (spends API credit; see
`evals/README.md`). `tests/evals.test.sh` checks their structure offline.

Guard behaviour lives in `tests/guard-bash.cases` (`allow` or `block`, a tab, then the command). Add a line
there when you fix a bypass or a false positive.

## Safety
Push, merge, tag, publish, and deploy always require explicit approval.
