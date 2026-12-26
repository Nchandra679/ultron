# ultron

ultron is a [Claude Code](https://code.claude.com/docs/en/overview) plugin that gives Claude a consistent way to take a change from idea to production, and guardrails that catch common mistakes along the way.

It adds three things:

- **Commands for each phase of the work**, from requirements (`/ultron:discover`) through planning, review and pull request to release and incidents.
- **Guardrails that run as hooks.** They block common destructive shell commands and pushes to `main`, ask you before other pushes, publishes, pull request comments and destructive SQL, stop likely secrets from being written, and remind Claude to run your checks before it finishes. They can also run a fast lint or type check after every edit.
- **Project memory in your repo.** A small `.ultron/` folder holds your build and test commands, requirements, decisions and lessons. Commands and recent lessons are loaded into each new session.

The guardrails are a safety net, not a security boundary. [What they do not catch](docs/hooks.md#limits) is worth reading before you rely on them.

## Quick start

You need Claude Code, `git`, `bash` and [`jq`](https://jqlang.org/download/). Without `jq` the hooks turn themselves off, and ultron warns you when a session starts. ultron is tested on Linux and developed on macOS; Windows is untested. To open pull requests from Claude you will usually also want the [GitHub CLI](https://cli.github.com/), signed in.

**1. Install the plugin.** In Claude Code:

```
/plugin marketplace add Nchandra679/ultron
/plugin install ultron@ultron
/reload-plugins
```

**2. Set up a repo.** Open Claude Code in a git repository and run:

```
/ultron:init
```

Claude finds your build, lint and test commands, asks you to confirm them, and writes `.ultron/project.md`. Several guardrails only run in repos that have this file.

**3. Make a change.** On a new branch, describe it to the plan command. For example:

```
/ultron:plan add rate limiting to the login endpoint
```

Claude reads the code, presents a plan and waits for your approval. Once the change is written, run `/ultron:ship` to check it and `/ultron:pr` to open a pull request.

[Getting started](docs/getting-started.md) walks through these steps, including the prompts you will see and the optional always-on rules.

## Commands

You do not have to use every phase. For a small fix, `/ultron:debug` and `/ultron:pr` may be all you need. If you are unsure where you are, run `/ultron:lifecycle`.

| When you want to | Run |
|---|---|
| Set up ultron in a repo | `/ultron:init` |
| See which phase you are in and what comes next | `/ultron:lifecycle` |
| Turn an idea into testable requirements | `/ultron:discover` |
| Compare approaches and record the decision | `/ultron:design` |
| Plan a change before any code is written | `/ultron:plan` |
| Find and fill test gaps | `/ultron:test` |
| Find the cause of a bug and fix it with a regression test | `/ultron:debug` |
| Review the current changes for security problems | `/ultron:secure` |
| Update docs to match the current changes | `/ultron:docs` |
| Run every pre-merge check in one go | `/ultron:ship` |
| Commit and open a pull request (never merges) | `/ultron:pr` |
| Review someone else's pull request (posts only what you approve) | `/ultron:review-pr` |
| Prepare a version, changelog and release notes | `/ultron:release` |
| Deploy with checks and a rollback plan | `/ultron:deploy` |
| Change a database schema or its data in safe steps | `/ultron:migrate` |
| Handle an outage or write a postmortem | `/ultron:incident` |
| Upgrade dependencies, refactor or triage debt | `/ultron:maintain` |

Most commands start a *skill*, a set of instructions for that kind of work. Claude can also pick up the matching skill when you ask in plain words, but it does not always do so. Use the command when you want to be sure.

## Documentation

| Read this | For |
|---|---|
| [Getting started](docs/getting-started.md) | Your first change with ultron, step by step |
| [Commands, skills and agents](docs/commands.md) | What each command does, what it writes and where it stops for approval |
| [Hooks and guardrails](docs/hooks.md) | What is blocked, what prompts you, what is added to the session, and the limits |
| [Configuration](docs/configuration.md) | `.ultron/project.md`, environment variables, rules and models |
| [Troubleshooting](docs/troubleshooting.md) | Common problems, turning things off, updating and uninstalling |
| [Contributing](CONTRIBUTING.md) | Tests, evals, versioning and releases |
| [Changelog](CHANGELOG.md) | What changed in each version |

## License

[MIT](LICENSE)
