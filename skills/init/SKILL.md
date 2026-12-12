---
name: init
description: Use when setting up ultron in a repo, or when .ultron/project.md is missing. Detects build/test/lint/deploy commands and writes .ultron/project.md after you confirm them.
---
# Init: set up ultron in this repo

1. If `.ultron/project.md` exists, read it and report what is filled and what is empty. Never overwrite it; offer to fill gaps only.
2. Detect commands from the repo, not from guesses. Check, in this order, and note the file each value came from:
   - `package.json` scripts (and the lockfile for the package manager), `Makefile`/`justfile` targets, `pyproject.toml`/`tox.ini`/`noxfile.py`, `go.mod`, `Cargo.toml`, `pom.xml`/`build.gradle`.
   - `.github/workflows/*.yml` and other CI config for the commands CI actually runs.
   - `README`/`CONTRIBUTING` setup sections for install and run-locally.
   - Branch naming and commit style from `git log --oneline -20` and `git branch -a`.
   - Environments: look for deploy scripts, `Dockerfile`, `terraform/`, `k8s/`, `fly.toml`, `vercel.json`. Record what exists; leave production empty rather than inventing it.
3. Show the detected values in a short table (field, value, source) and mark anything uncertain. Ask the user to confirm or correct. Ask only about what could not be detected.
4. Write `.ultron/project.md` from `${CLAUDE_PLUGIN_ROOT}/templates/project.md`, filling confirmed values and leaving unknown ones empty. Drop the instruction comment only if the user asks. Never put secrets, tokens, or passwords in it: it is loaded into every session and may be committed.
4b. Mention the optional `require-plan: on` switch (edits prompt until a plan is approved for the branch). Leave it empty unless the user wants it. Gates (verify/review state, Stop hook) are active in any repo that has this file.
5. Artifact folders (`requirements/`, `adr/`, `postmortems/`, `runbooks/`) are created by the skill that writes the first file in them. Do not create empty folders.
6. Ask once how to treat `.ultron/` in git. Default: commit everything except `memory.md`, and offer to add `.ultron/memory.md` to `.gitignore`. Change `.gitignore` only if the user agrees. Do not commit anything yourself.
7. Tell the user the file loads automatically at the start of every session (startup, resume, clear, compact) and what to run next (`/ultron:lifecycle`).

Output: `.ultron/project.md` plus a short summary of what was detected, confirmed, and left empty.
Done when: the file exists, every value in it was confirmed by the user or came from a named file, and no secrets are in it.
