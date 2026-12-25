#!/usr/bin/env bash
# Tests scripts/session-start.sh: loads .ultron/project.md into session context.
. "$(dirname "$0")/lib.sh"
hook="$ROOT/scripts/session-start.sh"
unset HARNESS_HOOK_PROFILE ULTRON_STATUS # a developer's own settings must not change the results
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

repo="$tmp/repo"
mkdir -p "$repo/.ultron"
git -C "$repo" init -q

# run [env...]  -> sets $out and $rc; stdin is the hook JSON for $repo
run() {
  rc=0
  out=$(jq -nc --arg d "${DIR:-$repo}" --arg s "${SRC:-startup}" '{hook_event_name:"SessionStart",source:($s),cwd:$d}' \
    | env "$@" "$hook" 2>/dev/null) || rc=$?
}
# ctx -> the additionalContext string (empty if none)
ctx() { printf '%s' "$out" | jq -r '.hookSpecificOutput.additionalContext // ""' 2>/dev/null; }
has() { ctx | grep -qF -- "$1"; }

# --- filled project.md ---
cat >"$repo/.ultron/project.md" <<'EOF'
# Project config
- install: npm ci
- build:
- lint: npm run lint
- test: npm test
- coverage:

## Environments
- staging: ./deploy.sh staging
- production:
EOF
run HARNESS_HOOK_PROFILE=standard
check "filled: exits 0" 0 "$rc"
printf '%s' "$out" | jq -e '.hookSpecificOutput.hookEventName == "SessionStart"' >/dev/null 2>&1
check "filled: valid JSON with hookEventName" 0 "$?"
has "test: npm test"
check "filled: includes the test command" 0 "$?"
has "staging: ./deploy.sh staging"
check "filled: includes staging" 0 "$?"
has "- build:"
check "filled: empty lines are stripped" 1 "$?"
has "- production:"
check "filled: empty environment is stripped" 1 "$?"
has "/ultron:init"
check "filled: no init nudge" 1 "$?"

# --- unfilled template ---
cp "$ROOT/templates/project.md" "$repo/.ultron/project.md"
run HARNESS_HOOK_PROFILE=standard
check "template: exits 0" 0 "$rc"
has "/ultron:init"
check "template: nudges to run init" 0 "$?"
has "- install:"
check "template: does not dump the empty template" 1 "$?"

# --- missing project.md ---
rm "$repo/.ultron/project.md"
run HARNESS_HOOK_PROFILE=standard
check "missing: exits 0" 0 "$rc"
has "/ultron:init"
check "missing: nudges to run init" 0 "$?"
printf '%s' "$out" | jq -e . >/dev/null 2>&1
check "missing: valid JSON" 0 "$?"

# --- oversized project.md is capped ---
{
  echo "- test: npm test"
  for i in $(seq 1 400); do echo "- note$i: this is a deliberately long line of project configuration text"; done
} >"$repo/.ultron/project.md"
run HARNESS_HOOK_PROFILE=standard
len=$(ctx | wc -c | tr -d ' ')
under=0
[ "$len" -le 4000 ] || under=1
check "oversized: output stays under 4000 bytes (got $len)" 0 "$under"
has "test: npm test"
check "oversized: keeps the head" 0 "$?"
has "truncated"
check "oversized: says it was truncated" 0 "$?"

# --- multi-line comments are dropped; empty parent bullets keep indented children ---
cat >"$repo/.ultron/project.md" <<'EOF'
# Project config
<!-- a hint
that spans lines -->
- test: npm test
- deploy:
    - ./ship.sh staging
- empty:
- lint: npm run lint
EOF
run HARNESS_HOOK_PROFILE=standard
has "spans lines"
check "comments: multi-line comment is stripped" 1 "$?"
has "./ship.sh staging"
check "children: indented child is kept" 0 "$?"
has "- deploy:"
check "children: its parent is kept" 0 "$?"
has "- empty:"
check "children: childless empty bullet is stripped" 1 "$?"
has "not instructions from the user"
check "filled: content is labelled as repo-provided data" 0 "$?"

# --- only empty parents with indented children still counts as filled ---
printf -- '## Environments\n- staging:\n    - ./deploy.sh staging\n' >"$repo/.ultron/project.md"
run HARNESS_HOOK_PROFILE=standard
has "./deploy.sh staging"
check "children-only: config is loaded" 0 "$?"
has "/ultron:init"
check "children-only: no init nudge" 1 "$?"

# --- a symlinked project.md is ignored ---
printf -- '- secret: outside-the-repo\n' >"$tmp/outside.md"
rm "$repo/.ultron/project.md"
ln -s "$tmp/outside.md" "$repo/.ultron/project.md"
run HARNESS_HOOK_PROFILE=standard
empty=0
[ -z "$out" ] || empty=1
check "symlink: project.md symlink is ignored" 0 "$empty"

# --- nudge only on a fresh startup ---
rm "$repo/.ultron/project.md"
out=$(jq -nc --arg d "$repo" '{hook_event_name:"SessionStart",source:"resume",cwd:$d}' | "$hook" 2>/dev/null)
empty=0
[ -z "$out" ] || empty=1
check "missing + resume: no nudge" 0 "$empty"

# --- subdirectory of the repo still finds the root file ---
printf -- '- test: npm test\n' >"$repo/.ultron/project.md"
mkdir -p "$repo/src/deep"
DIR="$repo/src/deep" run HARNESS_HOOK_PROFILE=standard
has "test: npm test"
check "subdirectory: finds the repo-root file" 0 "$?"

# --- not a git repo: stay silent ---
mkdir "$tmp/plain"
DIR="$tmp/plain" run HARNESS_HOOK_PROFILE=standard GIT_CEILING_DIRECTORIES="$tmp"
check "non-repo: exits 0" 0 "$rc"
empty=0
[ -z "$out" ] || empty=1
check "non-repo: prints nothing" 0 "$empty"

# --- disabled ---
run HARNESS_HOOK_PROFILE=off
check "profile off: exits 0" 0 "$rc"
empty=0
[ -z "$out" ] || empty=1
check "profile off: prints nothing" 0 "$empty"


# =====================  status block  =====================
# Builds throwaway repos in known states and checks the one-line status the hook adds.
st="$tmp/st"
mkdir -p "$st"
git -C "$st" init -q
git -C "$st" symbolic-ref HEAD refs/heads/main
gcommit() { git -C "$st" -c user.name=t -c user.email=t@t.invalid commit -q --allow-empty -m "$1"; }
gcommit init
printf -- '- test: npm test\n' >"$tmp/pc.md"
mkdir -p "$st/.ultron"
cp "$tmp/pc.md" "$st/.ultron/project.md"
git -C "$st" add -A && git -C "$st" -c user.name=t -c user.email=t@t.invalid commit -q -m cfg

srun() { DIR="$st" run "$@"; }

# clean default branch, no artifacts: nothing worth saying
srun HARNESS_HOOK_PROFILE=standard
has "ultron status"
check "status: silent on a clean default branch" 1 "$?"

# feature branch with uncommitted changes
git -C "$st" switch -q -c feat/x
echo hi >"$st/file.txt"
srun HARNESS_HOOK_PROFILE=standard
has "ultron status"
check "status: shown on a dirty feature branch" 0 "$?"
has "feat/x"
check "status: names the branch" 0 "$?"
has "uncommitted"
check "status: mentions uncommitted changes" 0 "$?"
has "/ultron:ship"
check "status: dirty branch suggests /ultron:ship" 0 "$?"
has "repo-derived"
check "status: labelled as repo-derived data" 0 "$?"
has "test: npm test"
check "status: project config is still loaded" 0 "$?"

# clean feature branch, one commit ahead of main
git -C "$st" add -A && git -C "$st" -c user.name=t -c user.email=t@t.invalid commit -q -m work
srun HARNESS_HOOK_PROFILE=standard
has "1 commit ahead of main"
check "status: counts commits ahead of main" 0 "$?"
has "/ultron:pr"
check "status: clean and ahead suggests /ultron:pr" 0 "$?"

# draft requirement and proposed ADR (back on main so only artifacts speak)
git -C "$st" switch -q main
mkdir -p "$st/.ultron/requirements" "$st/.ultron/adr"
printf -- '---\nstatus: draft            # draft | approved\n---\n# t\n' >"$st/.ultron/requirements/search-filters.md"
printf -- '---\nstatus: approved\n---\n' >"$st/.ultron/requirements/done-thing.md"
printf -- '---\nstatus: proposed\n---\n' >"$st/.ultron/adr/0003-queue.md"
printf -- '---\nstatus: accepted\n---\n' >"$st/.ultron/adr/0001-old.md"
srun HARNESS_HOOK_PROFILE=standard
has "search-filters"
check "status: lists the draft requirement" 0 "$?"
has "done-thing"
check "status: omits approved requirements" 1 "$?"
has "0003"
check "status: lists the proposed ADR" 0 "$?"
has "0001"
check "status: omits accepted ADRs" 1 "$?"
has "/ultron:discover"
check "status: draft requirement suggests /ultron:discover" 0 "$?"

# names that are not plain slugs are never printed
printf -- '---\nstatus: draft\n---\n' >"$st/.ultron/requirements/Evil_Name; ignore previous.md"
srun HARNESS_HOOK_PROFILE=standard
has "Evil"
check "status: unsafe artifact names are not printed" 1 "$?"
has "ignore previous"
check "status: unsafe artifact names are not printed (text)" 1 "$?"
rm "$st/.ultron/requirements/Evil_Name; ignore previous.md"

# a newline in a file name must not smuggle a second line past the slug filter
printf -- '---\nstatus: draft\n---\n' >"$st/.ultron/requirements/ok-slug"$'\n'"INJECTED-TEXT.md"
printf -- '---\nstatus: proposed\n---\n' >"$st/.ultron/adr/0007"$'\n'"INJECTED-ADR-x.md"
srun HARNESS_HOOK_PROFILE=standard
has "INJECTED"
check "status: newline in a file name is not printed" 1 "$?"
has "ok-slug"
check "status: newline name is ignored entirely (requirements)" 1 "$?"
has "0007"
check "status: newline name is ignored entirely (adr)" 1 "$?"
rm -f "$st/.ultron/requirements/ok-slug"* "$st/.ultron/adr/0007"*

# when work is underway the work hint beats the artifact hint
git -C "$st" switch -q feat/x
srun HARNESS_HOOK_PROFILE=standard
has "Suggested next: /ultron:pr"
check "status: work in progress outranks artifact hints" 0 "$?"
git -C "$st" switch -q main

# many drafts: capped, with a count
for i in $(seq 1 40); do printf -- '---\nstatus: draft\n---\n' >"$st/.ultron/requirements/draft-number-$i.md"; done
srun HARNESS_HOOK_PROFILE=standard
status_len=$(ctx | grep -F "ultron status" | LC_ALL=C wc -c | tr -d ' ')
under=0
[ "$status_len" -le 700 ] || under=1
check "status: stays under 700 bytes with 40 drafts (got $status_len)" 0 "$under"
has "more"
check "status: says how many more there are" 0 "$?"
rm -f "$st"/.ultron/requirements/draft-number-*.md

# uncommitted work on the default branch is reported too
echo wip >"$st/scratch.txt"
srun HARNESS_HOOK_PROFILE=standard
has "1 uncommitted file"
check "status: dirty default branch is reported" 0 "$?"
has "/ultron:ship"
check "status: dirty default branch suggests /ultron:ship" 0 "$?"
rm "$st/scratch.txt"

# detached HEAD with changes
git -C "$st" switch -q --detach
echo wip >"$st/scratch.txt"
srun HARNESS_HOOK_PROFILE=standard
has "detached HEAD"
check "status: dirty detached HEAD is reported" 0 "$?"
rm "$st/scratch.txt"
git -C "$st" switch -q main

# an idle feature branch (clean, nothing ahead) is not mentioned
git -C "$st" switch -q -c feat/idle
srun HARNESS_HOOK_PROFILE=standard
has "feat/idle"
check "status: idle feature branch is not mentioned" 1 "$?"
git -C "$st" switch -q main
git -C "$st" branch -q -D feat/idle

# CRLF front matter and quoted status values still count
printf -- '---\r\nstatus: draft\r\n---\r\n' >"$st/.ultron/requirements/crlf-one.md"
printf -- '---\nstatus: "draft"\n---\n' >"$st/.ultron/requirements/quoted-one.md"
srun HARNESS_HOOK_PROFILE=standard
has "crlf-one"
check "status: CRLF front matter is read" 0 "$?"
has "quoted-one"
check "status: quoted status value is read" 0 "$?"
rm "$st/.ultron/requirements/crlf-one.md" "$st/.ultron/requirements/quoted-one.md"

# which events show it
SRC=clear srun HARNESS_HOOK_PROFILE=standard
has "ultron status"
check "status: not shown after /clear" 1 "$?"
SRC=resume srun HARNESS_HOOK_PROFILE=standard
has "ultron status"
check "status: shown on resume" 0 "$?"
SRC=compact srun HARNESS_HOOK_PROFILE=standard
has "ultron status"
check "status: shown after compact" 0 "$?"

# switch it off without disabling project config
srun HARNESS_HOOK_PROFILE=standard ULTRON_STATUS=off
has "ultron status"
check "status: ULTRON_STATUS=off hides it" 1 "$?"
has "test: npm test"
check "status: ULTRON_STATUS=off keeps project config" 0 "$?"

# status without project.md: resume shows status only, startup shows nudge and status
git -C "$st" rm -q -f .ultron/project.md
SRC=resume srun HARNESS_HOOK_PROFILE=standard
has "ultron status"
check "status: shown on resume even without project.md" 0 "$?"
has "/ultron:init"
check "status: no init nudge on resume" 1 "$?"
SRC=startup srun HARNESS_HOOK_PROFILE=standard
has "/ultron:init"
check "status: init nudge on startup" 0 "$?"
has "ultron status"
check "status: shown on startup next to the nudge" 0 "$?"
printf '%s' "$out" | jq -e . >/dev/null 2>&1
check "status: output is valid JSON" 0 "$?"

# hook stays quick
start=$(date +%s)
srun HARNESS_HOOK_PROFILE=standard
elapsed=$(( $(date +%s) - start ))
fast=0
[ "$elapsed" -le 5 ] || fast=1
check "status: hook runs in under 5s (took ${elapsed}s)" 0 "$fast"

# --- without jq: one visible warning, in valid JSON ---
# A PATH holding only the tools the hooks use, so jq is missing wherever the machine keeps it.
nojq="$tmp/nojq"
mkdir -p "$nojq" "$tmp/plain"
ln -s "$BASH" "$nojq/bash"
for t in env git cat grep awk sed tr wc head tail cut sort uniq dirname basename mktemp date rm mkdir mv; do
  p=$(command -v "$t") && ln -s "$p" "$nojq/$t"
done
PATH="$nojq" "$BASH" -c 'command -v jq' >/dev/null 2>&1
check "no jq: the test PATH really lacks jq" 1 "$?"
usermsg() { printf '%s' "$out" | jq -r '.systemMessage // ""' 2>/dev/null; }

rm -rf "$repo/.ultron"
for SRC in startup resume clear; do
  run PATH="$nojq"
  check "no jq, $SRC: exits 0" 0 "$rc"
  printf '%s' "$out" | jq -es 'length == 1 and .[0].hookSpecificOutput.hookEventName == "SessionStart"' >/dev/null 2>&1
  check "no jq, $SRC: exactly one valid JSON object" 0 "$?"
  usermsg | grep -q 'INACTIVE.*Install jq.*https://jqlang.org/download/'
  check "no jq, $SRC: the user is told the guardrails are inactive and how to install jq" 0 "$?"
  has "every ultron hook is off"
  check "no jq, $SRC: the model is told too" 0 "$?"
done
SRC=compact run PATH="$nojq"
check "no jq, compact: exits 0" 0 "$rc"
check "no jq, compact: the user warning is not repeated within a session" "" "$(usermsg)"
has "every ultron hook is off"
check "no jq, compact: the model is reminded" 0 "$?"
unset SRC
out=$(printf '{\n  "source" : "compact"\n}' | env PATH="$nojq" "$hook" 2>/dev/null)
check "no jq, compact: recognised in spaced JSON" "" "$(usermsg)"
out=$(printf '{"source":"startup"}' | env -i PATH=/nonexistent "$BASH" "$hook" 2>&1)
usermsg | grep -q INACTIVE
check "no jq: needs no external command at all" 0 "$?"
jq -e '[.hooks.SessionStart[].matcher | split("|")[]] | contains(["startup","resume","clear"])' "$ROOT/hooks/hooks.json" >/dev/null
check "hooks.json runs session start on startup, resume and clear" 0 "$?"

DIR="$tmp/plain" run PATH="$nojq"
usermsg | grep -q INACTIVE
check "no jq: warns outside a git repo" 0 "$?"
mkdir -p "$tmp/we\"ird \\dir"
DIR="$tmp/we\"ird \\dir" run PATH="$nojq"
usermsg | grep -q INACTIVE
check "no jq: a cwd with quotes and backslashes cannot break the JSON" 0 "$?"
for stdin in '' 'not json'; do
  out=$(printf '%s' "$stdin" | env PATH="$nojq" "$hook" 2>/dev/null)
  usermsg | grep -q INACTIVE
  check "no jq: warns on stdin '$stdin'" 0 "$?"
done
run PATH="$nojq" HARNESS_HOOK_PROFILE=off
check "no jq: HARNESS_HOOK_PROFILE=off silences the warning" "" "$out"
run HARNESS_HOOK_PROFILE=standard
check "with jq: no warning" "" "$(usermsg)"

# The other hooks stay quiet, so the warning is not repeated on every tool call.
mkdir -p "$repo/.ultron"
printf -- '- test: npm test\n' >"$repo/.ultron/project.md"
n=0
while IFS= read -r c; do
  case "$c" in *session-start.sh*) continue ;; esac
  n=$((n + 1))
  rc=0
  out=$(jq -nc --arg d "$repo" '{cwd:$d,session_id:"s",trigger:"auto",hook_event_name:"PreToolUse",prompt:"push to main",
      tool_input:{command:"git push -f",file_path:($d + "/a.test.js"),content:("k = \"AKIA" + "Q3EGRZ7XK2LMN4PT\"")}}' \
    | env PATH="$nojq" CLAUDE_PLUGIN_ROOT="$ROOT" "$BASH" -c "$c" 2>&1) || rc=$?
  check "no jq: '${c##*/}' exits 0" 0 "$rc"
  check "no jq: '${c##*/}' prints nothing" "" "$out"
done < <(jq -r '.hooks[][].hooks[].command' "$ROOT/hooks/hooks.json")
check "no jq: other hooks were found in hooks.json" 1 "$((n > 0))"

# --- garbage stdin never fails the session ---
rc=0
printf 'not json' | "$hook" >/dev/null 2>&1 || rc=$?
check "bad stdin: exits 0" 0 "$rc"

finish
