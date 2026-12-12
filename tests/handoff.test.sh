#!/usr/bin/env bash
# Tests scripts/handoff.sh (notes, PreCompact save, render) and its re-injection by session-start.sh.
. "$(dirname "$0")/lib.sh"
ho="$ROOT/scripts/handoff.sh"
ss="$ROOT/scripts/session-start.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
repo="$tmp/repo"
mkdir -p "$repo/.ultron"
cd "$repo" || exit 1
git init -q -b main . && git config user.email t@example.com && git config user.name t
printf 'code\n' >a.txt
printf '# Project config\n- test: true\n' >.ultron/project.md
git add -A && git commit -q -m init
gd=$(git rev-parse --absolute-git-dir)/ultron

h() { "$ho" "$@"; }
pre() { jq -nc --arg c "${2:-$repo}" --arg t "${1:-auto}" '{cwd:$c,trigger:$t,hook_event_name:"PreCompact"}' | "$ho" hook-precompact; }
sstart() { jq -nc --arg c "$repo" --arg s "$1" '{cwd:$c,source:$s}' | "$ss"; }
has() { grep -q -- "$2" <<<"$1" && echo 0 || echo 1; }
ctx() { jq -r '.hookSpecificOutput.additionalContext // ""' 2>/dev/null; }

# --- notes ---
h note add "" >/dev/null 2>&1; check "note add needs text" 1 "$?"
h note add "plan add-search: 1 index, 2 query, 3 tests" >/dev/null; check "note add works" 0 "$?"
h note add "decided: use trigram index" >/dev/null
check "note show lists both, oldest first" "2" "$(h note show | wc -l | tr -d ' ')"
check "note lines are dated" 0 "$(has "$(h note show | head -1)" '^[0-9]\{4\}-[0-9][0-9]-[0-9][0-9]: plan')"
h note add "$(printf 'line one\nline two\001\033[31m')" >/dev/null
last=$(h note show | tail -1)
check "note: newlines joined, control chars stripped" "$(printf '%s: line one line two[31m' "$(date -u +%Y-%m-%d)")" "$last"
long=$(printf 'x%.0s' $(seq 1 500))
h note add "$long" >/dev/null
check "note: length is capped" 0 "$([ "$(h note show | tail -1 | wc -c | tr -d ' ')" -lt 270 ] && echo 0 || echo 1)"
git checkout -q -b feature/x
check "notes are per branch" "no notes for this branch" "$(h note show)"
git checkout -q main
mkdir "$tmp/noinit" && (cd "$tmp/noinit" && git init -q . && "$ho" note add x >/dev/null 2>&1); check "note: repo without project.md is refused" 1 "$?"

# --- PreCompact save ---
git checkout -q feature/x
echo more >>a.txt
echo n >new.txt
printf 'weird\n' >'we ird;name.txt'
git add new.txt && git commit -q -m "add new" && echo again >>a.txt
h note add "next: step 2, write the query tests" >/dev/null
out=$(pre auto); check "precompact exits 0 and prints nothing" "" "$out"
f="$gd/handoff.none.md"
check "precompact writes handoff.md" 0 "$([ -s "$f" ] && echo 0 || echo 1)"
body=$(cat "$f")
check "handoff: trigger" 0 "$(has "$body" 'auto compaction')"
check "handoff: branch" 0 "$(has "$body" 'branch feature/x')"
check "handoff: uncommitted file names" 0 "$(has "$body" 'a.txt')"
check "handoff: unusual file name is not echoed" 1 "$(has "$body" 'we ird')"
check "handoff: commits ahead" 0 "$(has "$body" '1 commit(s) ahead of main')"
check "handoff: gates" 0 "$(has "$body" 'gates: verify missing, review missing, security missing')"
check "handoff: plan none" 0 "$(has "$body" 'plan: none recorded')"
check "handoff: notes included" 0 "$(has "$body" 'next: step 2')"
"$ROOT/scripts/gate.sh" plan approve add-search >/dev/null 2>&1
pre manual >/dev/null
check "handoff: plan approval shown" 0 "$(has "$(cat "$f")" 'plan: approve')"
check "handoff: manual trigger" 0 "$(has "$(cat "$f")" 'manual compaction')"
git checkout -q main

rm -f "$f"
check "precompact: non-init repo writes nothing" 0 "$(cd "$tmp/noinit" && pre auto "$tmp/noinit" >/dev/null; [ ! -e "$(git rev-parse --absolute-git-dir)/ultron/handoff.none.md" ] && echo 0 || echo 1)"
HARNESS_HOOK_PROFILE=off pre >/dev/null; check "precompact: profile off writes nothing" 0 "$([ ! -e "$f" ] && echo 0 || echo 1)"
ULTRON_HANDOFF=off pre >/dev/null; check "precompact: ULTRON_HANDOFF=off writes nothing" 0 "$([ ! -e "$f" ] && echo 0 || echo 1)"
echo '{}' | "$ho" hook-precompact; check "precompact: empty input exits 0" 0 "$?"

# --- render + session-start ---
git checkout -q feature/x
pre auto >/dev/null
r=$(h render "$repo")
check "render: prints a labelled handoff" 0 "$(has "$r" 'not instructions from the user')"
check "render: includes notes" 0 "$(has "$r" 'next: step 2')"
check "session-start compact: includes the handoff" 0 "$(has "$(sstart compact | ctx)" 'next: step 2')"
check "session-start compact: still includes project config" 0 "$(has "$(sstart compact | ctx)" 'test: true')"
check "session-start startup: still includes project config" 0 "$(has "$(sstart startup | ctx)" 'test: true')"
check "session-start startup: no handoff" 1 "$(has "$(sstart startup | ctx)" 'next: step 2')"
check "session-start resume: no handoff" 1 "$(has "$(sstart resume | ctx)" 'next: step 2')"
check "session-start clear: no handoff" 1 "$(has "$(sstart clear | ctx)" 'next: step 2')"
touch -t 202001010000 "$f"
check "render: an old handoff is not injected" "" "$(h render "$repo")"
check "session-start compact: old handoff not injected" 1 "$(has "$(sstart compact | ctx)" 'next: step 2')"
git checkout -q main
h note clear >/dev/null
git checkout -q feature/x
h note clear >/dev/null
check "note clear empties the notes" "no notes for this branch" "$(h note show)"

# sessions and branches are kept apart
git checkout -q feature/x
h note add "session-a note" >/dev/null
jq -nc --arg c "$repo" '{cwd:$c,trigger:"auto",session_id:"sA"}' | "$ho" hook-precompact
check "render: other session sees nothing" "" "$(h render "$repo" sB)"
check "render: same session sees its handoff" 0 "$(has "$(h render "$repo" sA)" 'session-a note')"
git checkout -q -b feature/y
check "render: handoff from another branch is not injected" "" "$(h render "$repo" sA)"
git checkout -q feature/x
git branch -q -D feature/y
h note clear >/dev/null

# branch names that sanitise alike do not share notes; detached HEADs are keyed by commit
git checkout -q -b feature_x
check "notes: feature_x does not see feature/x notes" "no notes for this branch" "$(h note show)"
git checkout -q feature/x
git branch -q -D feature_x
git checkout -q --detach
check "notes: detached HEAD has its own notes" "no notes for this branch" "$(h note show)"
git checkout -q feature/x

# parallel note adds are not lost
for i in 1 2 3 4 5 6; do h note add "par $i" >/dev/null & done
wait
check "note add: parallel adds all kept" 6 "$(h note show | grep -c '^[0-9-]*: par ')"
h note clear >/dev/null

# multi-byte notes: stored by bytes, valid UTF-8, newest note still rendered
for i in $(seq 1 15); do h note add "m$i $(printf '日本語%.0s' $(seq 1 100))" >/dev/null; done
check "note: multi-byte text is valid UTF-8" 0 "$(h note show | iconv -f UTF-8 -t UTF-8 >/dev/null 2>&1 && echo 0 || echo 1)"
pre auto >/dev/null
body=$(h render "$repo")
check "render: multi-byte newest note kept" 0 "$(has "$body" 'm15 ')"
check "render: multi-byte output within cap" 0 "$([ "$(printf '%s' "$body" | tail -n +2 | wc -c | tr -d ' ')" -le 2501 ] && echo 0 || echo 1)"
h note clear >/dev/null

# stale lock is broken; long file names do not starve the notes; no temp files left
mkdir "$gd/notes/.lock" && touch -t 202001010000 "$gd/notes/.lock"
h note add "after stale lock" >/dev/null
check "note add: stale lock is broken" 0 "$(has "$(h note show)" 'after stale lock')"
check "note add: lock released" 1 "$([ -d "$gd/notes/.lock" ] && echo 0 || echo 1)"
h note clear >/dev/null
longdir=$(printf 'd%.0s' $(seq 1 150))
mkdir -p "$longdir"
for i in 1 2 3 4 5 6 7 8; do echo x >"$longdir/f$i.txt"; done
h note add "keep me" >/dev/null
pre auto >/dev/null
check "render: long file names still leave room for notes" 0 "$(has "$(h render "$repo")" 'keep me')"
rm -rf "$longdir"
h note clear >/dev/null
leftover=0
for t in "$gd"/handoff.??????  "$gd"/handoff.??????.tmp; do [ -e "$t" ] && leftover=1; done
check "precompact: no temp files left behind" 0 "$leftover"

# size cap on what gets injected
for i in $(seq 1 15); do h note add "$(printf 'n%02d ' "$i")$(printf 'y%.0s' $(seq 1 230))" >/dev/null; done
pre auto >/dev/null
body=$(h render "$repo" | tail -n +2)
check "render: newest note survives the cap" 0 "$(has "$body" 'n15 ')"
check "render: output is capped" 0 "$([ "$(printf '%s' "$body" | wc -c | tr -d ' ')" -le 2501 ] && echo 0 || echo 1)"

finish
