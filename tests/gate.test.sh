#!/usr/bin/env bash
# Tests scripts/gate.sh: fingerprint, run/pass/status/missing, Stop hook, plan hook, and the guard's
# gate note, all in a throwaway git repo.
. "$(dirname "$0")/lib.sh"
gate="$ROOT/scripts/gate.sh"
guard="$ROOT/scripts/guard-bash.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
repo="$tmp/repo"
mkdir -p "$repo/.ultron"
cd "$repo" || exit 1
git init -q . && git config user.email t@example.com && git config user.name t
printf 'code\n' >a.txt
printf '# Project config\n- build:\n- lint:\n- test: true\n' >.ultron/project.md
git add -A && git commit -q -m init

# jqok <json> <filter>: 0 only when there is output and the filter holds (jq -e on empty input
# exits 0 in some jq versions, which would make these checks pass vacuously).
jqok() { [ -n "$1" ] && printf '%s' "$1" | jq -e "$2" >/dev/null 2>&1 && echo 0 || echo 1; }
g() { "$gate" "$@"; }                       # run in $repo
hook() { jq -nc --arg c "$repo" --arg s "${2:-s1}" --arg f "${3:-$repo/a.txt}" --argjson a "${4:-false}" \
  '{cwd:$c,session_id:$s,tool_input:{file_path:$f},stop_hook_active:$a}' | "$gate" "$1"; }

# --- fingerprint ---
fp1=$(g fingerprint)
check "fingerprint is a tree id" 0 "$([ ${#fp1} -ge 40 ] && echo 0 || echo 1)"
check "fingerprint is stable" "$fp1" "$(g fingerprint)"
printf 'more\n' >>a.txt
fp2=$(g fingerprint)
check "fingerprint changes on edit" 1 "$([ "$fp1" = "$fp2" ] && echo 0 || echo 1)"
printf 'new\n' >b.txt
check "fingerprint sees untracked files" 1 "$([ "$fp2" = "$(g fingerprint)" ] && echo 0 || echo 1)"
fp3=$(g fingerprint)
git add -A && git commit -q -m c2
check "fingerprint is unchanged by committing the same code" "$fp3" "$(g fingerprint)"
echo "note" >>.ultron/project.md
check "fingerprint ignores .ultron/" "$fp3" "$(g fingerprint)"
git checkout -q .ultron/project.md

# .ultron/ itself ignored by git: tracked here (added before the ignore rule), untracked below
printf '.ultron/\n' >.gitignore
fpi=$(g fingerprint); check "fingerprint works when a tracked .ultron/ is ignored" 0 "$?"
echo "note" >>.ultron/project.md
check "fingerprint ignores edits in a tracked, ignored .ultron/" "$fpi" "$(g fingerprint)"
git checkout -q .ultron/project.md
rm .gitignore
check "fingerprint leaves the real index alone" "" "$(git status --porcelain)"

ign="$tmp/ignored"
mkdir -p "$ign/.ultron"
git init -q "$ign"
printf '.ultron/\n' >"$ign/.gitignore"
printf 'code\n' >"$ign/a.txt"
printf '# Project config\n- test: true\n' >"$ign/.ultron/project.md"
gi_run() { (cd "$ign" && "$gate" "$@"); }
fpi=$(gi_run fingerprint); check "fingerprint works when .ultron/ is ignored" 0 "$?"
check "fingerprint of an ignored .ultron/ repo has only the code" ".gitignore a.txt" \
  "$(git -C "$ign" ls-tree -r --name-only "$fpi" 2>/dev/null | tr '\n' ' ' | sed 's/ $//')"
echo "note" >>"$ign/.ultron/project.md"
check "fingerprint ignores edits in an ignored .ultron/" "$fpi" "$(gi_run fingerprint)"
gi_run trust "$(gi_run commands 2>/dev/null | sed -n 's/^id: //p')" >/dev/null 2>&1
gi_run run verify >/dev/null 2>&1; check "run verify works when .ultron/ is ignored" 0 "$?"
echo x >>"$ign/a.txt"
check "ignored .ultron/: verify goes stale after an edit" 0 "$(gi_run status 2>/dev/null | grep -q 'verify .*stale' && echo 0 || echo 1)"
jq -nc --arg c "$ign" --arg f "$ign/a.txt" '{cwd:$c,session_id:"i1",tool_input:{file_path:$f}}' | "$gate" hook-edit >/dev/null
out=$(jq -nc --arg c "$ign" '{cwd:$c,session_id:"i1",stop_hook_active:false}' | "$gate" hook-stop)
check "stop: blocks unverified code when .ultron/ is ignored" 0 "$(jqok "$out" '.decision=="block"')"
# a real git add error (nested repo without a commit) still fails, ignored .ultron/ or not
git init -q "$ign/nested"
gi_run fingerprint >/dev/null 2>&1; check "fingerprint fails on a git add error (.ultron/ ignored)" 1 "$([ $? -ne 0 ] && echo 1 || echo 0)"
rm "$ign/.gitignore"
gi_run fingerprint >/dev/null 2>&1; check "fingerprint fails on a git add error (.ultron/ not ignored)" 1 "$([ $? -ne 0 ] && echo 1 || echo 0)"

# --- status / run / pass ---
check "status: verify missing at first" 0 "$(g status 2>/dev/null | grep -q 'verify .*missing' && echo 0 || echo 1)"
g run verify >/dev/null 2>&1; check "run verify is refused until the commands are trusted" 1 "$?"
g trust "$(g commands 2>/dev/null | sed -n 's/^id: //p')" >/dev/null 2>&1
check "trust records a sha256" 64 "$(tr -d '\n' <"$(git rev-parse --absolute-git-dir)/ultron/trusted" | wc -c | tr -d ' ')"
empty_bin="$tmp/nohash"; mkdir -p "$empty_bin"; ln -s "$(command -v bash)" "$empty_bin/bash"
for t in git jq cut tr sed grep head cat mkdir cp rm mktemp date wc dirname basename cksum; do p=$(command -v $t) && ln -sf "$p" "$empty_bin/$t"; done
PATH="$empty_bin" "$gate" run verify >/dev/null 2>&1; check "run verify fails closed without a sha256 tool" 1 "$?"
g run verify >/dev/null 2>&1; check "run verify passes with a passing test command" 0 "$?"
check "status: verify fresh after run" 0 "$(g status 2>/dev/null | grep -q 'verify .*fresh' && echo 0 || echo 1)"
echo x >>a.txt
check "status: verify stale after an edit" 0 "$(g status 2>/dev/null | grep -q 'verify .*stale' && echo 0 || echo 1)"

printf '# Project config\n- test: false\n' >.ultron/project.md
g run verify >/dev/null 2>&1; check "changed commands need a new trust" 1 "$?"
g trust "$(g commands 2>/dev/null | sed -n 's/^id: //p')" >/dev/null 2>&1
g run verify >/dev/null 2>&1; check "run verify fails when the test command fails" 1 "$?"
check "failed run does not refresh the gate" 0 "$(g status 2>/dev/null | grep -q 'verify .*stale' && echo 0 || echo 1)"
printf '# Project config\n- build:\n' >.ultron/project.md
g trust "$(g commands 2>/dev/null | sed -n 's/^id: //p')" >/dev/null 2>&1
g run verify >/dev/null 2>&1; check "run verify fails with no commands configured" 1 "$?"
printf '# Project config\n- test: true\n' >.ultron/project.md
g trust "$(g commands 2>/dev/null | sed -n 's/^id: //p')" >/dev/null 2>&1

g pass verify >/dev/null 2>&1; check "pass verify without --manual is refused" 1 "$?"
g pass verify --manual >/dev/null 2>&1; check "pass verify --manual needs a note" 1 "$?"
g pass verify --manual "ran by hand" >/dev/null 2>&1; check "pass verify --manual with a note works" 0 "$?"
check "status shows manual" 0 "$(g status 2>/dev/null | grep -q 'manual' && echo 0 || echo 1)"
g pass nonsense >/dev/null 2>&1; check "unknown gate is refused" 1 "$?"

# --- missing ---
check "missing lists review (not recorded)" "review" "$(g missing)"
g pass review >/dev/null 2>&1
check "missing is empty when verify and review are fresh" "" "$(g missing)"
echo y >>a.txt
check "missing lists both after an edit" "verify, review" "$(g missing)"
check "missing is silent with ULTRON_GATES=off" "" "$(ULTRON_GATES=off g missing)"
check "missing is silent with the hook profile off" "" "$(HARNESS_HOOK_PROFILE=off g missing)"
git checkout -q a.txt

# --- Stop hook ---
out=$(hook hook-stop); check "stop: allows when nothing was edited" "" "$out"
hook hook-edit s1 "$repo/a.txt" >/dev/null
echo z >>a.txt
out=$(hook hook-stop)
check "stop: blocks edited, unverified code" 0 "$(jqok "$out" '.decision=="block"')"
out=$(hook hook-stop s1 "$repo/a.txt" true); check "stop: does not loop when stop_hook_active" "" "$out"
out=$(hook hook-stop s2); check "stop: other sessions are unaffected" "" "$out"
g run verify >/dev/null 2>&1
out=$(hook hook-stop); check "stop: allows once verify is fresh" "" "$out"
echo more >>a.txt
out=$(hook hook-stop); check "stop: blocks again after another edit" 0 "$(jqok "$out" '.decision=="block"')"
git checkout -q a.txt

hook hook-edit s3 "$repo/README.md" >/dev/null; echo d >>a.txt
out=$(hook hook-stop s3); check "stop: a docs-only edit does not arm the gate" "" "$out"
hook hook-edit s7 "$repo/requirements.txt" >/dev/null
out=$(hook hook-stop s7); check "stop: a .txt edit (e.g. requirements.txt) arms the gate" 0 "$(jqok "$out" '.decision=="block"')"
hook hook-edit s4 "$repo/.ultron/requirements/x.md" >/dev/null
out=$(hook hook-stop s4); check "stop: .ultron edits do not arm the gate" "" "$out"
hook hook-edit s5 "$repo/a.txt" >/dev/null
out=$(ULTRON_GATES=off hook hook-stop s5); check "stop: ULTRON_GATES=off disables" "" "$out"
out=$(HARNESS_HOOK_PROFILE=off hook hook-stop s5); check "stop: profile off disables" "" "$out"
git checkout -q a.txt

# not set up with init: gates do not apply
mv .ultron "$tmp/ultron-off"
hook hook-edit s6 "$repo/a.txt" >/dev/null; echo e >>a.txt
out=$(hook hook-stop s6); check "stop: no .ultron/project.md means no gate" "" "$out"
check "missing: no .ultron/project.md means silent" "" "$(g missing)"
mv "$tmp/ultron-off" .ultron
git checkout -q a.txt

# --- plan hook ---
out=$(hook hook-plan); check "plan: require-plan unset means silent" "" "$out"
printf '# Project config\n- test: true\n- require-plan: on\n' >.ultron/project.md
out=$(hook hook-plan)
check "plan: asks when no plan is approved" 0 "$(jqok "$out" '.hookSpecificOutput.permissionDecision=="ask"')"
out=$(hook hook-plan s1 "$repo/docs/x.md"); check "plan: markdown edits are exempt" "" "$out"
out=$(hook hook-plan s1 "$repo/.ultron/adr/0001-x.md"); check "plan: .ultron edits are exempt" "" "$out"
g plan skip >/dev/null 2>&1; check "plan skip needs a reason" 1 "$?"
g plan approve my-plan >/dev/null 2>&1; check "plan approve works" 0 "$?"
out=$(hook hook-plan); check "plan: silent once approved" "" "$out"
check "plan status reports approval" 0 "$(g plan status | grep -q 'plan approve' && echo 0 || echo 1)"
git checkout -q -b other
out=$(hook hook-plan); check "plan: approval is per branch" 0 "$(jqok "$out" '.hookSpecificOutput.permissionDecision=="ask"')"
g plan skip "typo fix" >/dev/null 2>&1
out=$(hook hook-plan); check "plan: a recorded skip also silences" "" "$out"
git checkout -q master 2>/dev/null || git checkout -q main
printf '# Project config\n- test: true\n' >.ultron/project.md

# --- state-file hook ---
out=$(hook hook-state s1 "$repo/.git/ultron/gates/review")
check "state: write into .git/ultron asks" 0 "$(printf '%s' "$out" | jq -e '.hookSpecificOutput.permissionDecision=="ask"' >/dev/null 2>&1 && echo 0 || echo 1)"
out=$(hook hook-state s1 "$repo/a.txt"); check "state: ordinary file is quiet" "" "$out"

# --- guard adds the gate note to push / pr create ---
echo f >>a.txt
gi() { jq -nc --arg c "$1" --arg d "$repo" '{tool_input:{command:$c},cwd:$d}' | ULTRON_GUARD_BRANCH=feature/x "$guard" 2>/dev/null; }
check "guard: gh pr create names stale gates" 0 "$(gi 'gh pr create' | jq -r '.hookSpecificOutput.permissionDecisionReason' | grep -q 'Gates not current.*verify' && echo 0 || echo 1)"
check "guard: git push names stale gates" 0 "$(gi 'git push origin feature' | jq -r '.hookSpecificOutput.permissionDecisionReason' | grep -q 'Gates not current' && echo 0 || echo 1)"
g run verify >/dev/null 2>&1; g pass review >/dev/null 2>&1
check "guard: no gate note once verify and review are fresh" 1 "$(gi 'git push origin feature' | jq -r '.hookSpecificOutput.permissionDecisionReason' | grep -q 'Gates not current' && echo 0 || echo 1)"

finish
