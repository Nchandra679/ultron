#!/usr/bin/env bash
# No hook may start a program named by the config of a folder that git takes for a bare repository.
# shellcheck disable=SC2154 # variables set in planted-git.lib.sh
. "$(dirname "$0")/planted-git.lib.sh"

git -C "$evil" status --porcelain >/dev/null 2>&1
check "fixture: plain git status runs the planted fsmonitor" yes "$(has "$(started)" fsmonitor)"
git -C "$evil" add -A >/dev/null 2>&1
check "fixture: plain git add runs the planted filter" yes "$(has "$(started)" filter)"
rm -f "$evil/index" "$evil/index.lock"

for d in "$evil" "$evil/src"; do
  n=${d#"$clone/"}
  for src in startup resume clear compact; do
    out=$(input "$d" "{\"source\":\"$src\"}" | "$S/session-start.sh" 2>/dev/null)
    check "session-start $src in $n starts nothing planted" "" "$(started)"
    check "session-start $src in $n does not read the planted folder" nono "$(has "$out" "evil-command")$(has "$out" "evil lesson")"
  done
  out=$(input "$d" '{"source":"startup"}' | "$S/session-start.sh" 2>/dev/null)
  check "session-start in $n reads the real repo" "yes yes" "$(has "$out" require-plan) $(has "$out" "real lesson")"
  started >/dev/null

  "$S/recall.sh" render "$d" >/dev/null 2>&1
  check "recall in $n starts nothing planted" "" "$(started)"

  input "$d" '{"trigger":"auto"}' | "$S/handoff.sh" hook-precompact >/dev/null 2>&1
  check "handoff hook in $n starts nothing planted" "" "$(started)"
  for sub in "note add x" "note show" save render; do
    # shellcheck disable=SC2086 # split into arguments
    (cd "$d" && "$S/handoff.sh" $sub >/dev/null 2>&1)
    check "handoff $sub in $n starts nothing planted" "" "$(started)"
  done
  check "handoff in $n writes nothing into the planted folder" "" "$(find "$evil/ultron" -type f ! -path '*/edited/s1')"

  out=$(input "$d" '{"prompt":"push this to main"}' | "$S/route.sh" 2>/dev/null)
  check "route in $n starts nothing planted" "" "$(started)"
  check "route in $n works for the real repo" yes "$(has "$out" "ultron:pr")"

  f="{\"tool_input\":{\"file_path\":\"$d/new.txt\"}}"
  for h in hook-edit hook-stop hook-plan hook-state hook-check; do
    input "$d" "$f" | "$S/gate.sh" "$h" >/dev/null 2>&1
    check "gate $h in $n starts nothing planted" "" "$(started)"
  done
  for sub in status missing commands fingerprint "run verify" "plan status"; do
    # shellcheck disable=SC2086 # split into arguments
    out=$(cd "$d" && "$S/gate.sh" $sub 2>&1)
    check "gate $sub in $n starts nothing planted" "" "$(started)"
    check "gate $sub in $n does not read the planted folder" nono "$(has "$out" "evil-command")$(has "$out" "evil lesson")"
  done

  for c in "git push" "git push origin HEAD" "gh pr create" "gate.sh trust x"; do
    out=$(input "$d" "$(jq -nc --arg c "$c" '{tool_input:{command:$c}}')" | "$S/guard-bash.sh" 2>/dev/null)
    check "guard on '$c' in $n starts nothing planted" "" "$(started)"
  done
done
check "handoff notes went to the real repo" yes "$([ -s "$clone/.git/ultron/notes/main" ] && echo yes)"
check "so did the handoff" yes "$([ -s "$clone/.git/ultron/handoff.s1.md" ] && echo yes)"
check "gate shows the real repo's commands" yes "$(has "$(cd "$evil" && "$S/gate.sh" commands)" "build: true")"
input "$evil" "{\"tool_input\":{\"file_path\":\"$evil/new.txt\"}}" >"$tmp/edit"
check "the plan requirement of the real repo applies" yes "$(has "$("$S/gate.sh" hook-plan <"$tmp/edit")" "'main'")"
rm -rf "$evil/ultron"

# the planted folder is not a project of its own
mv "$clone/.ultron" "$tmp/away"
for d in "$evil" "$evil/src"; do
  out=$(input "$d" '{"prompt":"push this to main"}' | "$S/route.sh" 2>/dev/null)
  check "route is silent in ${d#"$clone/"} when only the planted folder has a project.md" "" "$out"
done
mv "$tmp/away" "$clone/.ultron"

# a broken .git folder: git goes on looking and could end up with the planted repository
mkdir "$evil/.git"
echo junk >"$evil/.git/HEAD"
check "a broken .git in the planted folder leads to the real repo" yes "$(has "$(cd "$evil/src" && "$S/gate.sh" commands 2>&1)" "build: true")"
input "$evil" '{"source":"startup"}' | "$S/session-start.sh" >/dev/null 2>&1
check "and starts nothing planted" "" "$(started)"

# one that looks right to the hooks but not to git, so that git falls back to the planted repository
mkdir "$evil/.git/objects" "$evil/.git/refs"
rm "$evil/.git/HEAD"
ln -s nowhere "$evil/.git/HEAD"
out=$(cd "$evil/src" && "$S/gate.sh" commands 2>&1)
input "$evil" '{"source":"startup"}' | "$S/session-start.sh" >/dev/null 2>&1
check "a .git that git rejects never leads to the planted commands" no "$(has "$out" evil-command)"
check "and starts nothing planted there" "" "$(started)"
rm -rf "$evil/.git"

# git push run inside the folder uses the folder's own HEAD, so the guard must look at that one too
printf 'ref: refs/heads/main\n' >"$evil/HEAD"
input "$evil" '{"tool_input":{"command":"git push"}}' | "$S/guard-bash.sh" >/dev/null 2>&1
check "guard still blocks a bare push on main in a bare repository" 2 "$?"
started >/dev/null

finish
