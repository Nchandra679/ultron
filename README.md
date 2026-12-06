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

## Per-repo setup
Copy `templates/project.md` to `.ultron/project.md` and fill in build/test/deploy commands.
Artifacts are written to `.ultron/` (requirements, adr, postmortems, runbooks, memory.md, debt.md).

## Hooks
- guard-bash: blocks destructive commands (recursive delete of root/home, force push, push to main/master,
  hard reset to origin, namespace delete, infra teardown, DROP, piping curl to a shell).
  It matches text anywhere in the command, so even quoted mentions trigger it.
- post-edit: runs prettier/ruff/gofmt if installed
- secret-scan: flags likely secrets in edited files
Set HARNESS_HOOK_PROFILE=off to disable hooks.

## Safety
Push, merge, tag, publish, and deploy always require explicit approval.
