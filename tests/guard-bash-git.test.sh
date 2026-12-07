#!/usr/bin/env bash
# Tests guard-bash.sh branch detection against real repos (no ULTRON_GUARD_BRANCH override):
# the hook's cwd, `git -C <dir>`, and `cd <dir>` all decide which branch a bare push would update.
. "$(dirname "$0")/lib.sh"
guard="$ROOT/scripts/guard-bash.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

command -v git >/dev/null 2>&1 || { echo "guard-bash-git.test.sh: git not found, skipped"; exit 0; }
git init -q "$tmp/onmain" && git -C "$tmp/onmain" symbolic-ref HEAD refs/heads/main
git init -q "$tmp/onfeature" && git -C "$tmp/onfeature" symbolic-ref HEAD refs/heads/feature

# exit_code <cwd> <command>
exit_code() {
  local got=0
  jq -nc --arg c "$2" --arg d "$1" '{tool_input:{command:$c},cwd:$d}' \
    | env -u ULTRON_GUARD_BRANCH "$guard" >/dev/null 2>&1 || got=$?
  echo "$got"
}

main="$tmp/onmain"
feat="$tmp/onfeature"

check "main: bare push blocked" 2 "$(exit_code "$main" 'git push')"
check "main: push origin HEAD blocked" 2 "$(exit_code "$main" 'git push origin HEAD')"
check "feature: bare push allowed" 0 "$(exit_code "$feat" 'git push')"
check "feature: push origin HEAD allowed" 0 "$(exit_code "$feat" 'git push origin HEAD')"

check "feature cwd, git -C main blocked" 2 "$(exit_code "$feat" "git -C $main push")"
check "main cwd, git -C feature allowed" 0 "$(exit_code "$main" "git -C $feat push")"
check "feature cwd, cd main && push blocked" 2 "$(exit_code "$feat" "cd $main && git push")"
check "main cwd, cd feature && push allowed" 0 "$(exit_code "$main" "cd $feat && git push")"
check "relative cd resolves from cwd" 2 "$(exit_code "$tmp" 'cd onmain && git push')"
check "relative -C resolves from cwd" 2 "$(exit_code "$tmp" 'git -C onmain push origin HEAD')"
check "cd inside bash -c does not leak" 2 "$(exit_code "$main" "bash -c 'cd $feat'; git push")"

finish
