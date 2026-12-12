# ultron

A personal layer on top of Claude Code covering the full SDLC.

| Phase | Command | Skill / agent |
|---|---|---|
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
Copy `templates/project.md` to `.ultron/project.md` and fill in build/test/deploy commands.
Artifacts are written to `.ultron/` (requirements, adr, postmortems, runbooks, memory.md, debt.md).

## Hooks
- guard-bash: blocks destructive commands (recursive delete of root/home/system dirs, any force push,
  push to main/master including `HEAD:main` and a bare `git push` while on main, `--mirror`/`--all`,
  hard reset to a remote ref, namespace delete, terraform/tofu destroy, DROP via psql/mysql/sqlite3,
  piping curl/wget to a shell). It splits the command into segments and words, so text that is only
  quoted, echoed, in a heredoc or in a comment does not trigger it, and it looks inside `bash -c` and `eval`.
  It is a safety net, not a security boundary: variables, aliases and scripts can still get around it.
- post-edit: runs prettier/ruff/gofmt if installed
- secret-scan: blocks writes that contain likely secrets (cloud/provider keys, private keys, JWTs,
  `password = "..."` style assignments). It runs before the write and again on the saved file.
  Placeholders such as `YOUR_KEY` and env lookups are ignored.
Set HARNESS_HOOK_PROFILE=off to disable hooks.

## Tests
    bash tests/run.sh    # needs jq; CI runs it too

Guard behaviour lives in `tests/guard-bash.cases` (`allow` or `block`, a tab, then the command). Add a line
there when you fix a bypass or a false positive.

## Safety
Push, merge, tag, publish, and deploy always require explicit approval.
