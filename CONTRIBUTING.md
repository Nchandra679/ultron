# Contributing

Bug reports and pull requests are welcome. For a guard problem, include the exact command and whether it should have been allowed, prompted or blocked.

Report security problems privately, as described in the [security policy](SECURITY.md). Everyone taking part is expected to follow the [code of conduct](CODE_OF_CONDUCT.md).

## Layout

| Path | Contents |
|---|---|
| `commands/` | Commands that are not skills: `lifecycle`, `secure` and `ship`. Users type skills as commands too. Never add one with the same name as a skill: a command hides the skill. |
| `skills/<name>/SKILL.md` | Instructions for one type of work |
| `agents/` | Subagents, each with its own tools and model |
| `hooks/hooks.json` | Which script runs on which event |
| `scripts/` | The hook scripts, plus the `gate.sh` and `handoff.sh` tools that skills call |
| `templates/` | Starting points for files in `.ultron/` |
| `rules/` | Always-on rules, installed by `install.sh` and not by the plugin |
| `tests/` | Free, offline tests |
| `evals/` | Tests of model behaviour, which cost API credit |

Each script starts with a comment that explains how it works. Keep that comment and the pages in `docs/` in step with the code.

## Try a change locally

From your clone, start Claude Code with that copy of the plugin for one session:

```bash
claude --plugin-dir .
```

## Tests

You need `jq`. From the repo root:

```bash
bash tests/run.sh
```

The full run takes a couple of minutes. Each file also runs by itself, for example `bash tests/gate.test.sh`. CI runs the tests as well as `shellcheck -S warning` on `install.sh` and the scripts in `scripts/` and `tests/`.

What the tests expect of a change:

- **Shell guard:** add a line to `tests/guard-bash.cases` when you fix a bypass or a false positive. The format is `allow`, `ask` or `block`, a tab, then the command. The tests assume the branch is `feature/x`; write `block@main` to test another. Then run `bash tests/guard-bash.test.sh`.
- **Commands:** every command must appear in `README.md` as `/ultron:<name>`, and every `/ultron:<name>` in `README.md` must be a command or a skill.
- **Skills:** the `name:` must match the folder, and the text must have an `Output:` line and a `Done when` line.
- **Agents:** each must set a `model:`.

Scripts must work with bash 3.2, which macOS ships, and with both BSD and GNU tools.

## Evals

The 17 cases in `evals/` check whether the right skill is used and whether the rules hold. They spend API credit and are not run by CI. Read [`evals/README.md`](evals/README.md) for commands, current scores and their caveats before you run or quote them.

## Versioning

If you change anything in `skills/`, `agents/`, `commands/`, `hooks/`, `scripts/`, `rules/` or `templates/`:

1. Bump `version` in `.claude-plugin/plugin.json`, following semver. Users do not receive the change without this.
2. Add an entry to `CHANGELOG.md` under a heading for the new version.

CI fails a pull request that misses either step. Changes only to docs, tests or evals do not need a bump.

## Pull requests

Work on a branch and open the pull request against `main`. Keep it small, and say what changed, why and how you tested it.

## Releases

For maintainers, once the version bump is merged and CI is green:

1. Tag the merge commit on `main` as `v<version>`, matching `plugin.json`.
2. Push the tag and create a GitHub release from the changelog entry.
