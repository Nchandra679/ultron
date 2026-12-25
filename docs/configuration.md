# Configuration

ultron works without configuration, but several features only start once a repo has `.ultron/project.md`. Everything else is optional.

- [`.ultron/project.md`](#ultronprojectmd)
- [Environment variables](#environment-variables)
- [Rules](#rules)
- [Agent models](#agent-models)

## .ultron/project.md

Created by `/ultron:init` from [this template](../templates/project.md). You can edit it by hand. Claude sees it at the start of every session, so keep it short and never put secrets in it.

These fields are run or read by scripts:

| Field | Used for |
|---|---|
| `build`, `lint`, `test` | The [verify gate](hooks.md#gates-verify-review-and-security). Run in that order by `gate.sh run verify`, from the repo root, with `bash -c`. Empty fields are skipped. The first failure stops the run. |
| `lint-fast`, `typecheck` | Run after each file edit. See [below](#fast-checks). |
| `require-plan` | `on` makes code edits prompt until a plan is approved. See [below](#require-plan). |

The rest is information for Claude and is not run by any script:

| Field | Meaning |
|---|---|
| `install`, `test (single file)`, `coverage`, `audit (deps)`, `run locally` | Other project commands |
| `staging`, `production` | Deploy command, URL and health check for each environment |
| `version files`, `changelog`, `tag format` | Used when preparing a release |
| `branch naming`, `commit style` | Your conventions |

You can add your own headings and lines.

For the fields that are run or read by scripts, put the value on one line in this form. Backticks around the whole value are fine. Do not put a comment after `require-plan: on`, because the value must be exactly `on`.

```markdown
- test: npm test
- require-plan: on
```

Changing `build`, `lint`, `test`, `lint-fast` or `typecheck` means you will be asked to approve them again before they run.

Do not make this file, or the `.ultron` folder, a symbolic link. The hooks then ignore it, and `gate.sh` refuses to approve or run its commands.

### Fast checks

```markdown
- lint-fast: npx eslint "$ULTRON_FILE"
- typecheck: npx tsc --noEmit
```

Both are optional, and run after every edit once you [approve them](hooks.md#fast-checks). Pick commands that take a few seconds and do not change files.

`$ULTRON_FILE` is the full path of the edited file. Always keep the double quotes around it, so that names with spaces work. The file can be of any type, so if your tool only handles some, limit it:

```markdown
- lint-fast: case "$ULTRON_FILE" in *.py) ruff check "$ULTRON_FILE" ;; esac
```

### require-plan

```markdown
- require-plan: on
```

With this set, every code edit prompts you until Claude records an approved plan for the branch (`/ultron:plan`) or you agree to skip one. Setting `ULTRON_GATES=off` turns this off too.

## Environment variables

All of these are read by the hooks. The switches accept only the exact value `off`.

| Variable | Default | Effect |
|---|---|---|
| `HARNESS_HOOK_PROFILE` | `standard` | `off` disables **every** ultron hook, including the shell guard and secret scan |
| `ULTRON_GATES` | `on` | `off` disables the check when Claude finishes, the gate note in push prompts, and `require-plan` |
| `ULTRON_FAST_CHECKS` | `on` | `off` disables the fast checks after an edit |
| `ULTRON_FAST_CHECKS_TIMEOUT` | `30` | Seconds each fast check may take, from 1 to 250 |
| `ULTRON_TEST_GUARD` | `on` | `off` disables the test guard |
| `ULTRON_ROUTER` | `on` | `off` disables routing hints |
| `ULTRON_STATUS` | `on` | `off` hides the status line at session start |
| `ULTRON_MEMORY` | `on` | `off` stops loading lessons |
| `ULTRON_MEMORY_MAX` | `1500` | Most bytes of lessons to load; must be a whole number |
| `ULTRON_HANDOFF` | `on` | `off` disables the handoff and its notes |

The shell guard, secret scan, formatter and the prompt for editing gate records have no switch of their own. Only `HARNESS_HOOK_PROFILE=off` turns them off.

`ULTRON_GUARD_BRANCH` also exists, for ultron's own tests. Do not set it: it makes the guard believe you are on a different branch.

### Setting them

Add an `env` block to a Claude Code [settings file](https://code.claude.com/docs/en/settings):

```json
{
  "env": {
    "ULTRON_ROUTER": "off"
  }
}
```

| File | Applies to |
|---|---|
| `~/.claude/settings.json` | You, in every project |
| `.claude/settings.json` | Everyone using the repo |
| `.claude/settings.local.json` | You, in this repo |

Or set one for a single session when you start it:

```bash
ULTRON_ROUTER=off claude
```

Start a new session after changing a settings file. Asking Claude to run `export ULTRON_ROUTER=off` does not work, because hooks do not run inside that shell.

## Rules

`install.sh` copies [`rules/common/standards.md`](../rules/common/standards.md) to `~/.claude/rules/ultron/common/`, where Claude Code loads it in every project. [Getting started](getting-started.md#optional-always-on-rules) shows how to install it. To stop using it, delete `~/.claude/rules/ultron`.

You can edit the installed copy, but running `install.sh` again overwrites it.

## Agent models

Each [agent](commands.md#agents) sets its own model: `planner` and `tester` use `sonnet`, and the rest use your session's model.

`CLAUDE_CODE_SUBAGENT_MODEL` on its own has no effect on ultron's agents, because Claude Code only uses it for agents that set no model. To override them all, use Claude Code 2.1.257 or later and set both variables:

```json
{
  "env": {
    "CLAUDE_CODE_SUBAGENT_MODEL": "haiku",
    "CLAUDE_CODE_SUBAGENT_MODEL_FORCE": "1"
  }
}
```

This affects every subagent, not only ultron's. To change one agent, fork the repo and edit the `model:` line in `agents/<name>.md`. Edits to the installed plugin copy are lost when you update. See the [Claude Code subagent docs](https://code.claude.com/docs/en/sub-agents) for how a model is chosen.
