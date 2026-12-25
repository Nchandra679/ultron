# Commands, skills and agents

ultron has three kinds of building blocks:

- **Commands** are what you type, such as `/ultron:plan`. Most of them are skills; only `lifecycle`, `secure` and `ship` are separate command files.
- **Skills** hold the instructions for a type of work. You can type one as a command, and Claude can also load it by itself when your request matches.
- **Agents** are separate Claude instances with a narrow job and their own context, such as reviewing a diff they did not write.

These are instructions to a model, so Claude can deviate from them. Only [hooks](hooks.md) are enforced by code.

## Commands

Text after a command is passed along, for example `/ultron:debug the login test times out`.

| Command | Takes | What happens | Stops for your approval |
|---|---|---|---|
| `/ultron:init` | | Detects project commands and writes `.ultron/project.md`. Never overwrites an existing file; offers to fill gaps. | To confirm the detected values |
| `/ultron:lifecycle` | | Reports your current phase and suggests the next command. | |
| `/ultron:discover` | idea or problem | Asks up to five questions, then writes a requirements file with testable acceptance criteria. | On the requirements |
| `/ultron:design` | feature or change | Compares two or three approaches and writes a decision record (ADR). | On the decision |
| `/ultron:plan` | what to build or fix | Presents a goal, files, steps, risks and verification. | Before any code is edited |
| `/ultron:test` | area | Maps acceptance criteria to tests, adds missing ones, reports what is still uncovered. | |
| `/ultron:debug` | bug or failing test | Reproduces the problem, finds the root cause, writes a failing regression test, then fixes it. | |
| `/ultron:secure` | | Has the `security-reviewer` agent check the current diff, then addresses [BLOCKER](#agents) findings. | |
| `/ultron:docs` | | Updates docs that describe what changed in the current diff. | |
| `/ultron:ship` | | Runs the pre-merge checks [below](#what-ship-does). | |
| `/ultron:pr` | optional title | Verifies, commits and opens a pull request. Never merges. | Before pushing and opening the PR |
| `/ultron:review-pr` | PR number or URL | Reads someone else's PR with `gh`: intent, diff, discussion and CI. Drafts findings by severity. Does not run its code, touch your checkout or merge. | Before posting anything, and before running the PR's code |
| `/ultron:release` | optional version | Works out the version bump, updates the version files and changelog, and drafts release notes. | Before tagging, pushing or publishing |
| `/ultron:deploy` | environment | Runs pre-flight checks, deploys, then runs smoke tests. Rolls back first if they fail. | Before any deploy, with the commands and rollback path |
| `/ultron:migrate` | schema or data change | Plans a database change in expand/contract phases, tests it on a non-production copy, then carries it out one phase at a time. | On the plan, then before every production step and every destructive step |
| `/ultron:incident` | symptom or incident | Assesses impact and mitigates first. Afterwards, writes a postmortem. | Before any production action |
| `/ultron:maintain` | target | Refactors, upgrades dependencies one at a time, or records technical debt. | Before a large cleanup |

### What ship does

1. Updates docs, then runs the `verify` skill: build, lint, tests and a read through the diff.
2. Launches the `tester` and `reviewer` agents at the same time, on everything that differs from the default branch. The `security-reviewer` joins them if the change touches auth, input, data, dependencies or secrets.
3. Reads each agent's [verdict](#verdicts). If all pass, it goes to step 5.
4. Fixes every BLOCKER, adds missing tests, repeats verify, and has the changed code reviewed again. It does this at most twice. If a BLOCKER is still open, it stops and tells you.
5. Records the review, which prompts you, but only if the code is exactly what the reviewers last saw.
6. Saves reusable lessons to `.ultron/memory.md`.

It does not commit. That is left to `/ultron:pr`.

## Skills not listed above

These four skills are not in the table above, and you can call them the same way:

| Skill | Used by | What it does |
|---|---|---|
| `/ultron:verify` | `ship`, `pr`, `maintain`, `release` | Runs your checks and records the result for the exact code. |
| `/ultron:security` | `secure`, `ship` | The security checklist the reviewer agent follows. |
| `/ultron:tdd` | `debug` | Write a failing test, make it pass, then refactor. |
| `/ultron:remember` | `ship`, `debug` | Saves dated, reusable lessons to `.ultron/memory.md`. |

## Agents

| Agent | Job | Tools | Model |
|---|---|---|---|
| `planner` | Investigates the code and drafts a plan | Read, Grep, Glob | sonnet |
| `architect` | Compares designs and drafts an ADR | Read, Grep, Glob | same as your session |
| `debugger` | Reproduces a failure and finds the root cause | Read, Grep, Glob, Bash | same as your session |
| `tester` | Finds missing or weak tests | Read, Grep, Glob, Bash | sonnet |
| `reviewer` | Reviews the diff for bugs, security problems and missing tests | Read, Grep, Glob, Bash | same as your session |
| `security-reviewer` | Reviews the diff for security problems | Read, Grep, Glob, Bash | same as your session |

None of them has an edit tool, and those with Bash are told not to edit files. To change models, see [Configuration](configuration.md#agent-models).

Reviewers sort findings into **BLOCKER** (must be fixed before merging), **SHOULD FIX** and **NIT**.

### Verdicts

`tester`, `reviewer` and `security-reviewer` end their report with a JSON block:

```json
{"agent": "reviewer", "verdict": "fail", "blockers": [{"location": "src/api.ts:42", "issue": "null user is not handled"}]}
```

`verdict` is `pass` only if the review was finished and `blockers` is empty. `ship` and `secure` treat a missing, malformed or contradictory block as not a pass. A pass does not record anything by itself: you still get the prompt.

## Files ultron writes

Everything meant to be kept goes in `.ultron/` in your repo, created from [`templates/`](../templates) when first needed.

| Path | Written by | Notes |
|---|---|---|
| `project.md` | `init` | Your commands and conventions. See [Configuration](configuration.md#ultronprojectmd). |
| `requirements/<slug>.md` | `discover` | Starts as `status: draft`, then `approved`. |
| `adr/NNNN-<slug>.md` | `design` | Numbered from `0001`. To change a decision, a new ADR supersedes the old one. |
| `postmortems/YYYY-MM-DD-<slug>.md` | `incident` | Dated by the day of the incident. |
| `runbooks/<slug>.md` | `incident` | One for each failure that could recur. |
| `debt.md` | `maintain`, `migrate` | One table, highest priority first. |
| `memory.md` | `remember` | Lessons, loaded into later sessions. |

Requirements, ADRs, postmortems and runbooks link to each other through the `related:` field at the top of each file. Commit all of these except `memory.md`, which is best kept local.

ultron also keeps temporary state, such as check results and plan approvals, in the `ultron` folder inside your git directory. It is never committed.
