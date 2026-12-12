#!/usr/bin/env bash
# Tests scripts/session-start.sh: loads .ultron/project.md into session context.
. "$(dirname "$0")/lib.sh"
hook="$ROOT/scripts/session-start.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

repo="$tmp/repo"
mkdir -p "$repo/.ultron"
git -C "$repo" init -q

# run [env...]  -> sets $out and $rc; stdin is the hook JSON for $repo
run() {
  rc=0
  out=$(jq -nc --arg d "${DIR:-$repo}" '{hook_event_name:"SessionStart",source:"startup",cwd:$d}' \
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
[ -z "$out" ]
check "missing + resume: no nudge" 0 "$?"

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
[ -z "$out" ]
check "non-repo: prints nothing" 0 "$?"

# --- disabled ---
run HARNESS_HOOK_PROFILE=off
check "profile off: exits 0" 0 "$rc"
[ -z "$out" ]
check "profile off: prints nothing" 0 "$?"

# --- garbage stdin never fails the session ---
rc=0
printf 'not json' | "$hook" >/dev/null 2>&1 || rc=$?
check "bad stdin: exits 0" 0 "$rc"

finish
