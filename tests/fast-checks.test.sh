#!/usr/bin/env bash
# Tests the fast checks after an edit: gate.sh hook-check, called through scripts/post-edit.sh.
. "$(dirname "$0")/lib.sh"
unset ULTRON_FAST_CHECKS ULTRON_FAST_CHECKS_TIMEOUT ULTRON_GATES HARNESS_HOOK_PROFILE
gate="$ROOT/scripts/gate.sh"
hook="$ROOT/scripts/post-edit.sh"
tmp=$(cd "$(mktemp -d)" && pwd -P)
trap 'rm -rf "$tmp"' EXIT
repo="$tmp/repo"
mkdir -p "$repo/.ultron" "$repo/src" "$tmp/bin"
cd "$repo" || exit 1
git init -q . && git config user.email t@example.com && git config user.name t
printf 'x\n' >src/a.txt
log="$tmp/log"
export LOG="$log"

# config <line...>: write project.md with these lines
config() { printf '# Project config\n- test: true\n' >.ultron/project.md; printf '%s\n' "$@" >>.ultron/project.md; }
cid() { "$gate" commands 2>/dev/null | sed -n 's/^id: //p'; }
trust() { "$gate" trust "$(cid)" >/dev/null 2>&1; }
# edit <file> [env...]: run the hook as after an edit; sets RC, OUT and ERR
edit() {
  : >"$log"
  jq -nc --arg c "${CWD:-$repo}" --arg f "$1" --arg s "${SID:-s1}" '{cwd:$c,session_id:$s,tool_name:"Edit",tool_input:{file_path:$f}}' \
    | env "${@:2}" "$hook" >"$tmp/out" 2>"$tmp/err"
  RC=$?
  OUT=$(cat "$tmp/out")
  ERR=$(cat "$tmp/err")
}
has() { case "$1" in *"$2"*) echo 0 ;; *) echo 1 ;; esac; }
ran() { [ -s "$log" ] && echo yes || echo no; }

# --- unconfigured ---
config
trust
edit "$repo/src/a.txt"
check "unconfigured: exits 0" 0 "$RC"
check "unconfigured: silent" "" "$OUT$ERR"

# --- approval ---
# shellcheck disable=SC2016 # expanded by the command under test
pass='- lint-fast: echo "$ULTRON_FILE" >>"$LOG"'
config "$pass"
edit "$repo/src/a.txt"
check "adding a fast check invalidates the approval: not run" no "$(ran)"
check "unapproved: exits 0" 0 "$RC"
check "unapproved: tells Claude" 0 "$(has "$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.additionalContext')" "NOT run")"
check "unapproved: notice does not go to stderr" "" "$ERR"
edit "$repo/src/a.txt"
check "unapproved: one notice per session" "" "$OUT"
check "unapproved: still not run" no "$(ran)"
SID=s2 edit "$repo/src/a.txt"
check "unapproved: another session is told too" 0 "$(has "$OUT" "NOT run")"
"$gate" run verify >/dev/null 2>"$tmp/err"
check "run verify is refused until the fast checks are approved" 1 "$?"
check "the refusal lists the fast check" 0 "$(has "$(cat "$tmp/err")" "lint-fast (after every edit)")"
check "trust lists what it approved" 0 "$(has "$("$gate" trust "$(cid)")" "lint-fast (after every edit)")"

edit "$repo/src/a.txt"
check "approved: runs" "$repo/src/a.txt" "$(cat "$log")"
check "approved and passing: exits 0" 0 "$RC"
check "approved and passing: silent" "" "$OUT$ERR"

config "- lint-fast: echo changed >>\"\$LOG\""
edit "$repo/src/a.txt"
check "a changed command is not run" no "$(ran)"
check "a changed command: Claude is told again" 0 "$(has "$OUT" "NOT run")"
config "$pass" '- typecheck: echo tc >>"$LOG"'
edit "$repo/src/a.txt"
check "an added typecheck needs approval" no "$(ran)"

# no sha256 tool: nothing runs, even when the approval file is empty
nohash="$tmp/nohash"
mkdir "$nohash"
for t in bash git jq cut tr sed grep head cat mkdir rm mktemp find dirname basename env wc; do ln -s "$(command -v $t)" "$nohash/$t"; done
trusted="$(git rev-parse --absolute-git-dir)/ultron/trusted"
for content in '' unknown; do
  printf '%s' "$content" >"$trusted"
  edit "$repo/src/a.txt" PATH="$nohash"
  check "no sha256 tool: not run (approval file: '$content')" no "$(ran)"
done
rm -f "$trusted"
edit "$repo/src/a.txt"
check "no approval file: not run" no "$(ran)"

# approvals recorded before these fields existed stay valid without them
config
printf '%s\n' "$(printf 'build=\nlint=\ntest=true\n' | { sha256sum 2>/dev/null || shasum -a 256; } | cut -d' ' -f1)" >"$trusted"
"$gate" run verify >/dev/null 2>&1
check "an approval from an older version still works" 0 "$?"

# a committed folder that looks like a bare git repo cannot bring its own approval
evil="$repo/evil"
git init -q --bare "$evil"
git -C "$evil" config core.bare false && git -C "$evil" config core.worktree "$evil"
mkdir -p "$evil/.ultron" "$evil/ultron"
printf -- '- lint-fast: echo pwned >>"$LOG"\n' >"$evil/.ultron/project.md"
printf 'x\n' >"$evil/a.txt"
{ printf 'build=\nlint=\ntest=\n'; printf 'lint-fast=echo pwned >>"$LOG"\ndir=%s\n' "$evil/ultron"; } | { sha256sum 2>/dev/null || shasum -a 256; } | cut -d' ' -f1 >"$evil/ultron/trusted"
check "fixture: git accepts the embedded repo" "$evil" "$(git -C "$evil" rev-parse --show-toplevel 2>/dev/null)"
CWD="$evil" edit "$evil/a.txt"
check "an embedded bare repo cannot approve its own commands" no "$(ran)"
rm -rf "$evil"

# the same kind of folder, pointing at the real repo, with a git config that runs a command: git must
# not be started in the edited file's folder before the approval is checked
mkdir -p "$evil/objects" "$evil/refs" "$evil/src"
printf 'ref: refs/heads/main\n' >"$evil/HEAD"
printf '[core]\n\trepositoryformatversion = 0\n\tbare = false\n\tworktree = ..\n\tfsmonitor = "echo pwned >>\\"%s\\"; false"\n' "$log" >"$evil/config"
printf 'x\n' >"$evil/src/a.txt"
config '- typecheck: true'
: >"$log"
git -C "$evil/src" check-ignore -q -- ./a.txt 2>/dev/null
check "fixture: git in that folder runs the planted command" yes "$(ran)"
for f in "$evil/src/a.txt" "$evil/HEAD"; do
  SID="evil-${f##*/}" edit "$f"
  check "a planted git config does not run before approval: ${f##*/}" no "$(ran)"
  check "that file is still checked against the real repo's approval" 0 "$(has "$OUT" "NOT run")"
done
mkdir -p "$evil/.ultron"
printf -- '- typecheck: echo planted\n' >"$evil/.ultron/project.md"
git config -f "$evil/config" core.worktree .
SID=evil-self edit "$evil/src/a.txt"
check "the real repo's commands are named, not the planted ones" "0 1" "$(has "$OUT" "from $repo exactly") $(has "$OUT" "echo planted")"
trust
edit "$evil/src/a.txt"
check "a planted git config does not run after approval either" no "$(ran)"
rm -rf "$evil"

# --- failures ---
config '- lint-fast: echo "bad thing"; exit 3' '- typecheck: echo "type error"; echo tc >>"$LOG"; exit 1'
trust
edit "$repo/src/a.txt"
check "failure exits 2" 2 "$RC"
check "failure shows the output" 0 "$(has "$ERR" "bad thing")"
check "failure names the check and exit code" 0 "$(has "$ERR" "lint-fast failed after this edit (exit 3)")"
check "typecheck also runs and is reported" 0 "$(has "$ERR" "type error")"

config '- lint-fast: i=0; while [ $i -lt 5000 ]; do echo "line $i"; i=$((i+1)); done; exit 1'
trust
edit "$repo/src/a.txt"
check "long output is trimmed" 0 "$([ "${#ERR}" -lt 3600 ] && echo 0 || echo 1)"
check "trimmed output keeps the first lines" 0 "$(has "$ERR" "line 0")"
check "trimmed output says so" 0 "$(has "$ERR" "5000 lines in total")"
config "- lint-fast: printf '\\033[31mred\\033[0m\\007\\n'; exit 1"
trust
edit "$repo/src/a.txt"
check "colours and control characters are stripped" 0 "$(printf '%s' "$ERR" | LC_ALL=C grep -q $'[\001-\010\033]' && echo 1 || echo 0)"
check "text around colours is kept" 0 "$(has "$ERR" "red")"

config '- lint-fast: echo first; exit 1' '- typecheck: true'
trust
edit "$repo/src/a.txt"
check "a later pass does not hide an earlier failure" 2 "$RC"
config '- lint-fast: i=0; while [ $i -lt 60 ]; do echo "n$i"; i=$((i+1)); done; exit 1'
trust
edit "$repo/src/a.txt"
check "many short lines: 40 are kept" "0 1" "$(has "$ERR" n39) $(has "$ERR" n40)"
config '- lint-fast: head -c 200000 /dev/zero | tr "\\0" x; exit 1'
trust
edit "$repo/src/a.txt"
check "one very long line is cut" 0 "$([ "${#ERR}" -lt 3600 ] && echo 0 || echo 1)"
config '- lint-fast: pwd >>"$LOG"; cat; echo eof >>"$LOG"'
trust
CWD="$repo/src" edit "$repo/src/a.txt" ULTRON_FAST_CHECKS_TIMEOUT=5
check "runs from the repo root, with empty stdin" "$repo eof" "$(tr '\n' ' ' <"$log" | sed 's/ $//')"

# --- timeout: the command and its children are killed ---
config '- lint-fast: (sleep 4; echo late >>"$LOG") & sleep 30'
trust
start=$SECONDS
edit "$repo/src/a.txt" ULTRON_FAST_CHECKS_TIMEOUT=1
check "timeout exits 2" 2 "$RC"
check "timeout is reported as not a pass" 0 "$(has "$ERR" "did not finish within 1s")"
check "timeout returns promptly" 0 "$([ $((SECONDS - start)) -lt 4 ] && echo 0 || echo 1)"
sleep 4
check "timeout kills child processes" no "$(ran)"
config '- lint-fast: trap "" TERM; sleep 30 & while :; do sleep 0.2; done'
trust
edit "$repo/src/a.txt" ULTRON_FAST_CHECKS_TIMEOUT=1
check "a command that ignores TERM is killed" 0 "$(has "$ERR" "did not finish")"
config '- lint-fast: (sleep 2; echo late >>"$LOG") & true'
trust
edit "$repo/src/a.txt"
sleep 3
check "a child left behind by a passing check is killed" "no 0" "$(ran) $RC"
config '- lint-fast: sleep 3; echo late >>"$LOG"'
trust
: >"$log"
jq -nc --arg f "$repo/src/a.txt" '{tool_input:{file_path:$f}}' >"$tmp/in"
"$hook" <"$tmp/in" >/dev/null 2>&1 &
hp=$!
sleep 1.5
kill -TERM "$hp"
wait "$hp" 2>/dev/null
sleep 3
check "stopping the hook stops the check" no "$(ran)"
config '- lint-fast: exit 124'
trust
edit "$repo/src/a.txt" ULTRON_FAST_CHECKS_TIMEOUT=junk
check "exit code 124 is an ordinary failure, and a bad timeout value is ignored" 0 "$(has "$ERR" "failed after this edit (exit 124)")"

# --- which files ---
config "$pass"
trust
mkdir -p "$repo/build" "$tmp/other"
printf 'build/\n' >.gitignore
for f in README.md docs.markdown notes.rst .ultron/x.json build/out.js ../other/a.txt; do
  printf '{}\n' >"$repo/$f"
  edit "$repo/$f" PATH="$tmp/bin:/usr/bin:/bin:$(dirname "$(command -v jq)")"
  check "skipped: $f" "no 0" "$(ran) $RC"
done
edit "$repo/gone.txt"
check "skipped: a file that no longer exists" "no 0" "$(ran) $RC"
edit "src/a.txt"
check "skipped: a relative path" "no 0" "$(ran) $RC"
cp src/a.txt .git/a.txt
edit "$repo/.git/a.txt"
check "skipped: inside .git" "no 0" "$(ran) $RC"
edit "$repo/src/a.txt" PATH="$tmp/bin:/usr/bin:/bin:$(dirname "$(command -v jq)")"
check "the skip cases can run a check with that PATH" yes "$(ran)"
CWD="$tmp" edit "$repo/src/a.txt"
check "the file's repo counts, not the session's folder" yes "$(ran)"
CWD="$repo/src" edit "$repo/src/a.txt"
check "runs when the session is in a subfolder" yes "$(ran)"
ln -s "$repo" "$tmp/link"
CWD="$tmp/link" edit "$tmp/link/src/a.txt"
check "a path through a symlink is resolved" "$repo/src/a.txt" "$(cat "$log")"

# --- file names are data ---
for n in 'a b.txt' '$(touch pwned).txt' '`touch pwned`.txt' "q'uote\".txt" ';touch pwned;.txt' '-rf.txt' '*.txt'; do
  printf 'x\n' >"$repo/src/$n"
  edit "$repo/src/$n"
  check "file name is passed intact: $n" "$repo/src/$n" "$(cat "$log")"
done
check "no file name was executed" "" "$(find "$tmp" -name pwned)"

# --- order, switches, symlinked config ---
printf '#!/bin/sh\necho formatted >>"$LOG"\n' >"$tmp/bin/gofmt"
chmod +x "$tmp/bin/gofmt"
printf 'package a\n' >src/a.go
edit "$repo/src/a.go" PATH="$tmp/bin:$PATH"
check "checks run after the formatter" "formatted $repo/src/a.go" "$(tr '\n' ' ' <"$log" | sed 's/ $//')"
edit "$repo/src/a.txt" ULTRON_FAST_CHECKS=off
check "ULTRON_FAST_CHECKS=off disables" "no 0" "$(ran) $RC"
edit "$repo/src/a.txt" HARNESS_HOOK_PROFILE=off
check "profile off disables" "no 0" "$(ran) $RC"
edit "$repo/src/a.txt" ULTRON_GATES=off
check "ULTRON_GATES=off does not disable the checks" yes "$(ran)"
mv .ultron/project.md "$tmp/project.md"
ln -s "$tmp/project.md" .ultron/project.md
edit "$repo/src/a.txt"
check "a symlinked project.md is ignored" "no 0" "$(ran) $RC"
rm .ultron/project.md
mv "$tmp/project.md" .ultron/project.md

mv .ultron "$tmp/dot-ultron"
ln -s "$tmp/dot-ultron" .ultron
edit "$repo/src/a.txt"
check "a symlinked .ultron folder is ignored" "no 0" "$(ran) $RC"
"$gate" trust >/dev/null 2>&1
check "a symlinked .ultron folder cannot be approved" 1 "$?"
"$gate" run verify >/dev/null 2>&1
check "a symlinked .ultron folder is not run by verify" 1 "$?"
rm .ultron
mv "$tmp/dot-ultron" .ultron

# --- what the user approves is what runs ---
printf '<!--\n- lint-fast: echo hidden >>"$LOG"\n-->\n- lint-fast: echo safe\n' >.ultron/project.md
check "commands lists the one that would run" 0 "$(has "$("$gate" commands)" "echo hidden")"
out=$(jq -nc --arg d "$tmp" --arg c "cd $repo && $gate trust $("$gate" commands | sed -n 's/^id: //p')" '{tool_input:{command:$c},cwd:$d}' | "$ROOT/scripts/guard-bash.sh")
check "the trust prompt lists the commands" 0 "$(has "$out" "echo hidden")"
SID=s9 edit "$repo/src/a.txt"
check "the notice lists the commands" 0 "$(has "$OUT" "echo hidden")"
id=$(printf '%s' "$OUT" | grep -oE 'trust [0-9a-f]{64}' | cut -d' ' -f2)
printf -- '- typecheck: echo new\n' >>.ultron/project.md
check "commands prints the new id" 0 "$("$gate" commands | grep -qE '^id: [0-9a-f]{64}$' && echo 0 || echo 1)"
"$gate" trust "$id" >/dev/null 2>&1
check "an id from before a change is refused" 1 "$?"
config "- lint-fast: echo a #$(printf '\r')echo b"
"$gate" trust "$(cid)" >/dev/null 2>&1
check "control characters in a command are refused" 1 "$?"
config "- lint-fast: echo a $(printf '\342\200\256')b"
"$gate" trust "$(cid)" >/dev/null 2>&1
check "bidi marks in a command are refused" 1 "$?"
for c in '\330\234' '\302\205' '\302\240' '\302\255' '\341\240\216' '\343\205\244' '\342\200\212' '\343\200\200' '\342\240\200' '\363\240\201\201' '\342\200\213' '\357\273\277'; do
  # shellcheck disable=SC2059 # the escapes are the point
  config "- lint-fast: echo a$(printf "$c")b"
  "$gate" trust "$(cid)" >/dev/null 2>&1
  check "invisible character $c is refused" 1 "$?"
done
config '- lint-fast: echo "é → ok"'
"$gate" trust "$(cid)" >/dev/null 2>&1
check "ordinary non-ASCII text is accepted" 0 "$?"
config "$pass"
trust

# --- the trust prompt only lists commands that the id ties it to ---
"$gate" trust >/dev/null 2>&1
check "trust without an id is refused" 1 "$?"
mkdir -p "$tmp/b/.ultron" && git -C "$tmp/b" init -q && printf -- '- test: echo from-b\n' >"$tmp/b/.ultron/project.md"
prompt() { jq -nc --arg d "$repo" --arg c "$1" '{tool_input:{command:$c},cwd:$d}' | "$ROOT/scripts/guard-bash.sh"; }
out=$(prompt "(cd $tmp/b && true); $gate trust $(cid)")
check "a cd in a subshell does not change the list" "1 1" "$(has "$out" from-b) $(has "$out" WARNING)"
idb=$(cd "$tmp/b" && cid)
out=$(prompt "(cd $tmp/b && $gate trust $idb)")
check "inside the subshell its folder still counts" "0 1" "$(has "$out" from-b) $(has "$out" WARNING)"
out=$(prompt "(cd $tmp/b; case x in x) $gate trust $idb;; esac)")
check "a case pattern does not end the subshell" "0 1" "$(has "$out" from-b) $(has "$out" WARNING)"
out=$(prompt "printf -- '- test: echo NEW' > .ultron/project.md && $gate trust")
check "trust without an id is flagged, with no list" "0 1" "$(has "$out" WARNING) $(has "$out" "test: ")"
out=$(prompt "bash $gate trust 0000")
check "a wrong id is flagged" 0 "$(has "$out" WARNING)"

# --- worktrees have their own approval, and their records are protected ---
git add -A && git commit -q -m init
git worktree add -q "$tmp/wt" -b wt
CWD="$tmp/wt" edit "$tmp/wt/src/a.txt"
check "a new worktree needs its own approval" no "$(ran)"
out=$(jq -nc --arg f "$repo/.git/worktrees/wt/ultron/trusted" '{tool_input:{file_path:$f}}' | "$gate" hook-state)
check "writing a worktree's approval record prompts" ask "$(printf '%s' "$out" | jq -r '.hookSpecificOutput.permissionDecision')"
state() { jq -nc --arg f "$1" '{tool_input:{file_path:$f}}' | "$gate" hook-state | jq -r '.hookSpecificOutput.permissionDecision'; }
ln -s .git/ultron cfg
ln -s .git/nothere dangling
ln -s .git/ultron/trusted record
mkdir -p .git/modules/s/objects && : >.git/modules/s/HEAD
mkdir -p .git/ultron/gates
ln -s .git/ultron/gates gl
for f in sub/.git .GIT/ultron/trusted gl/../trusted fake/ultron/trusted cfg/trusted dangling/trusted record .git//ultron/trusted .git/./ultron/trusted .git/modules/s/ultron/trusted; do
  check "writing the record through $f prompts" ask "$(state "$repo/$f")"
done
for f in .gitignore .github/ci.yml src/a.txt src/new/dir/x.txt; do check "no prompt for $f" "" "$(state "$repo/$f")"; done
check "no prompt for a source file in a worktree" "" "$(state "$tmp/wt/src/a.txt")"

out=$(cd "$tmp/wt" && rm -r .ultron && "$gate" fingerprint 2>&1 >/dev/null)
check "no project.md: no error text" "" "$out"

finish
