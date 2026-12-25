# Troubleshooting

- [The hooks do nothing](#the-hooks-do-nothing)
- [A command was blocked](#a-command-was-blocked)
- [Too many prompts](#too-many-prompts)
- [Claude keeps being told to run verify](#claude-keeps-being-told-to-run-verify)
- [Verify is refused: commands have not been approved](#verify-is-refused-commands-have-not-been-approved)
- [Could not fingerprint the working tree](#could-not-fingerprint-the-working-tree)
- [A gate goes stale straight after it passes](#a-gate-goes-stale-straight-after-it-passes)
- [A secret was reported, but it is not one](#a-secret-was-reported-but-it-is-not-one)
- [Files are reformatted unexpectedly](#files-are-reformatted-unexpectedly)
- [Claude did not use the skill I expected](#claude-did-not-use-the-skill-i-expected)
- [Run gate.sh yourself](#run-gatesh-yourself)
- [Turn things off](#turn-things-off)
- [Update](#update)
- [Uninstall](#uninstall)

## The hooks do nothing

1. Check that `jq` is installed, by running `jq --version` in the terminal you start Claude Code from.
2. Check that the plugin is enabled: run `/plugin` and look for ultron. If you just installed it, run `/reload-plugins`.
3. Check that `HARNESS_HOOK_PROFILE` is not `off` in your shell or [settings files](configuration.md#setting-them).
4. Check that the repo has `.ultron/project.md`. Gates, routing hints and the handoff need it. Run `/ultron:init` if it is missing.

## A command was blocked

The message starts with `Blocked by ultron guard:` and gives the reason. What to do next depends on the command:

- **A push to `main`:** put the change on a branch and run `/ultron:pr`.
- **Anything else you really want to run:** run it yourself in a terminal outside Claude Code. There is no allowlist.

The message also mentions `HARNESS_HOOK_PROFILE=off`. That turns off every ultron hook, including the secret scan, so avoid it for a single command.

If the command is harmless and should not have been blocked, please [open an issue](https://github.com/Nchandra679/ultron/issues) with the exact command.

## Too many prompts

Prompts for pushes, tags, publishing and deploys come from the [shell command guard](hooks.md#prompts-you), and have no separate switch. For test file prompts, set `ULTRON_TEST_GUARD=off`. If every code edit prompts, `require-plan` is on: approve a plan for the branch, or remove the setting from `.ultron/project.md`.

## Claude keeps being told to run verify

Claude edited code in this session, and your checks have not passed since the last change. It can happen once each time Claude finishes a turn, until verify passes.

Ask Claude to run `/ultron:verify`. If the repo has no build, lint or test command, Claude can run suitable checks and record them by hand, which prompts you. To stop the reminders, set [`ULTRON_GATES=off`](configuration.md#environment-variables).

## Verify is refused: commands have not been approved

The full message says that `.ultron/project.md` commands have not been approved on this machine, or changed since. Read the listed commands, because they run with your privileges. If they are right, tell Claude so and allow the `gate.sh trust` prompt. Each clone and worktree needs its own approval.

## Could not fingerprint the working tree

This usually means git ignores the whole `.ultron/` folder. It is a known problem: gate commands fail with this message, even after `run verify` reports that your tests passed, and the reminder to verify silently stops.

Ignore only the memory file. In `.gitignore`, replace `.ultron/` with:

```
.ultron/memory.md
```

Then run verify again.

To keep all of these files out of git, use `.ultron/*` with the asterisk. Only ignoring the folder itself, as `.ultron/`, causes the problem.

## A gate goes stale straight after it passes

Something changed a file after the check. The usual cause is build or test output that git does not ignore: add it to `.gitignore`. Editing documentation makes a gate stale too.

## A secret was reported, but it is not one

Move the value to an environment variable, or use an obvious placeholder such as `your_password_here` in examples. Sample files can end in `.example` or `.sample`, which are not scanned. If the match was already in the file, it is reported on every edit until you change it. The [secret scan](hooks.md#secret-scan) section lists what it looks for.

If it was a real secret and it reached disk or git, replace it at the provider. Deleting it from the file is not enough.

## Files are reformatted unexpectedly

ultron runs prettier, ruff and other [formatters](hooks.md#formatter) if they are on your `PATH`, even in projects that do not use them. For prettier, list files to skip in `.prettierignore`. There is no separate switch for the formatter: to stop it, remove the tool from your `PATH` or turn off [every hook](configuration.md#environment-variables).

## Claude did not use the skill I expected

Skills are chosen by the model, so this happens. Run the command directly, such as `/ultron:plan`. [Routing hints](hooks.md#routing-hints) help for five common kinds of request. [`evals/README.md`](../evals/README.md) has test scores for most skills and explains their limits.

## Run gate.sh yourself

You rarely need this, since you can ask Claude. The script is inside the installed plugin, normally in a folder named after the version. To see the gates, first find your version:

```bash
ls ~/.claude/plugins/cache/ultron/ultron/
```

Then run this from your repo, with that version in place of `0.11.0`:

```bash
~/.claude/plugins/cache/ultron/ultron/0.11.0/scripts/gate.sh status
```

Run the script with no arguments to list its subcommands. The prompts described in these docs apply only to Claude; in your own terminal the commands run straight away.

## Turn things off

| To turn off | Do this |
|---|---|
| One feature | Set its [environment variable](configuration.md#environment-variables) to `off` |
| One feature, in one repo | Set the same variable in that repo's [`.claude/settings.local.json`](configuration.md#setting-them) |
| Every ultron hook, keeping the commands | Set `HARNESS_HOOK_PROFILE=off` |
| Gates, routing hints and handoff together, in one repo | Rename or delete `.ultron/project.md`. Claude then no longer sees your project commands either. |
| The whole plugin | Run `claude plugin disable ultron@ultron` |

## Update

ultron does not update by itself unless you turn on auto-update for its marketplace. In a terminal:

```bash
claude plugin marketplace update ultron
```

```bash
claude plugin update ultron@ultron
```

Then start a new session or run `/reload-plugins`. The [changelog](../CHANGELOG.md) lists what changed.

If you installed the rules, update them separately: run `git pull` in your clone, then `./install.sh` again.

## Uninstall

```bash
claude plugin uninstall ultron@ultron
```

```bash
claude plugin marketplace remove ultron
```

If you installed the rules, delete `~/.claude/rules/ultron` and your clone. Remove any `ULTRON_` or `HARNESS_HOOK_PROFILE` entries you added to settings files. Your repos keep their `.ultron/` folders, which are ordinary files you can keep or delete, and a small `ultron` folder of temporary state in the git directory.
