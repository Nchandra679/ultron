# Getting started

This guide takes you from install to your first pull request with ultron. It assumes you already use Claude Code and have a git repository to work in.

## 1. Install

Check that `jq` is available. The hooks need it. Without it they turn themselves off, and you see a warning that the guardrails are inactive each time a session starts.

```bash
jq --version
```

If that fails, install it with your package manager (`brew install jq`, `apt install jq`), then start a new session.

In Claude Code, add the marketplace and install the plugin:

```
/plugin marketplace add Nchandra679/ultron
/plugin install ultron@ultron
/reload-plugins
```

To check it worked, type `/ultron:` and look for the commands in the menu.

### Optional: always-on rules

A Claude Code plugin cannot ship rules, so ultron's short [standards file](../rules/common/standards.md) is installed separately. It tells Claude, in every project on your machine, to do things like run tests before claiming completion and get your approval before pushing or deploying. Read it first, and skip this step if you do not want it applied everywhere.

```bash
git clone https://github.com/Nchandra679/ultron.git
```

```bash
./ultron/install.sh
```

This copies the file to `~/.claude/rules/ultron/common/` and changes nothing else. The script then prints two `/plugin` commands that install from your local clone. Ignore them if you installed from GitHub above.

## 2. Set up your repo

Open Claude Code in your repository and run:

```
/ultron:init
```

Claude looks at files such as `package.json`, `Makefile`, `pyproject.toml` and your CI config, then shows you a table of the commands it found and where each came from. Correct anything that is wrong. Fields it cannot find stay empty.

The result is `.ultron/project.md`, which might contain:

```markdown
- install: npm ci
- build: npm run build
- lint: npm run lint
- test: npm test
```

Claude also asks how to treat `.ultron/` in git. The default is to commit everything except `.ultron/memory.md`.

From now on the file is loaded at the start of every session in this repo, so keep it short and never put secrets in it. See [Configuration](configuration.md#ultronprojectmd) for every field.

## 3. Plan a change

Create a branch, then describe what you want:

```
/ultron:plan add rate limiting to the login endpoint
```

Claude investigates and presents a goal, the files involved, steps, risks and how it will verify the result. Then it stops. Ask for changes, or approve it.

When you approve, Claude records the approval, and Claude Code asks you to allow a command containing `gate.sh plan approve`. `gate.sh` is the script ultron uses to record approvals and check results. The prompt is expected: ultron asks whenever an approval is recorded, so that Claude cannot do it without you knowing.

If you are not sure what to build yet, start with `/ultron:discover`. If there are several reasonable designs, use `/ultron:design` before planning.

## 4. Let Claude write it

Tell Claude to go ahead. While it works, the hooks run in the background:

- Supported files are formatted after each edit, if the formatter is installed.
- If you set up [fast checks](configuration.md#fast-checks), they run after each edit and Claude sees any failure.
- Edits that contain a likely secret are blocked.
- Edits that weaken a test, such as adding a `.skip`, prompt you first.
- If Claude tries to finish with unchecked code edits, it is sent back once to run your checks.

The first time Claude runs your checks in a repo, it must show you the commands (build, lint, test and any fast checks) and get your approval, because they run with your privileges. You will see a prompt for `gate.sh trust`. It appears again if those commands change, or in a new clone or worktree.

## 5. Check it

```
/ultron:ship
```

This takes longer than the other commands, because it starts several agents. It runs your build, lint and tests, looks for missing tests, updates docs, and has a separate reviewer agent read the diff. Changes that touch auth, input, data, dependencies or secrets also get a security review. Problems marked BLOCKER, meaning they must be fixed before merging, are fixed and reviewed again, for at most two rounds.

Recording the review prompts you to allow `gate.sh pass review`, and `gate.sh pass security` if there was a security review. You then get a summary of what passed, failed and was not run.

ultron calls each recorded result a **gate**. A gate applies to that exact version of the code, so any later edit makes it stale. [More about gates](hooks.md#gates-verify-review-and-security).

## 6. Open a pull request

```
/ultron:pr
```

This step usually relies on the [GitHub CLI](https://cli.github.com/) (`gh`), so install it and sign in first. Claude commits, then asks before pushing and before opening the pull request. The prompt tells you if verify or review is missing or out of date. ultron never merges for you.

## Next steps

- After merging, `/ultron:release` and `/ultron:deploy` cover shipping. Release stops before tagging or publishing, and deploy stops before running anything, each with a rollback path for you to approve.
- Come back later and run `/ultron:lifecycle` to see where you left off.
- To require an approved plan before code edits, turn on [`require-plan`](configuration.md#require-plan).
- To see exactly what is blocked and what is not, read [Hooks and guardrails](hooks.md).
