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

# a cd after a shell keyword counts only when its target exists; otherwise the earlier directory stands
check "main: loop cd to a variable, then push blocked" 2 "$(exit_code "$main" 'for d in a b; do cd "$d"; done; git push')"
check "main: then cd to a missing dir, push blocked" 2 "$(exit_code "$main" 'if false; then cd nope; fi; git push')"
check "main: ! cd to a missing dir, push blocked" 2 "$(exit_code "$main" '! cd nope; git push')"
check "feature cwd, then cd main && push blocked" 2 "$(exit_code "$feat" "if true; then cd $main && git push; fi")"
check "main cwd, { cd feature && push; } allowed" 0 "$(exit_code "$main" "{ cd $feat && git push; }")"
check "main cwd, cd to a dir made by the command still only asks" 0 "$(exit_code "$main" 'git worktree add ../wt && cd ../wt && git push')"

# a cd inside $(...) ends with it, also when its ")" is hidden by a case pattern
check "main cwd, cd feature in a cut command, push blocked" 2 "$(exit_code "$main" "x=\"\$(eval git push \$(cd $feat; case q in w) a;; esac))\"")"
check "feature cwd, cd main in a cut command, push allowed" 0 "$(exit_code "$feat" "x=\"\$(eval git push \$(cd $main; case q in w) a;; esac))\"")"
check "main cwd, push with cd feature in \$(...) blocked" 2 "$(exit_code "$main" "git push \$(cd $feat; echo)")"

# a cd in a subshell ends with it; the ")" of a case pattern does not end the subshell
check "main cwd, (cd feature); push blocked" 2 "$(exit_code "$main" "(cd $feat); git push")"
check "feature cwd, (cd main); push allowed" 0 "$(exit_code "$feat" "(cd $main); git push")"
while IFS= read -r body; do
  check "still in the subshell's folder: $body" 2 "$(exit_code "$feat" "(cd $main; $body)")"
  check "allowed in a feature folder: $body" 0 "$(exit_code "$main" "(cd $feat; $body)")"
  check "back in the first folder after: $body" 2 "$(exit_code "$main" "(cd $feat; ${body//git push/true}); git push")"
done <<'BODIES'
case x in x) git push;; esac
case x in (x) git push;; esac
case x in a|b) true;; x) git push;; esac
case x in a) true;; b) true;; esac; git push
case $(echo x) in x) git push;; esac
case x in @(x|y)) git push;; esac
case x in x) (true); git push;; esac
case x in x) case y in y) true;; esac; git push;; esac
if true; then case x in x) git push;; esac; fi
echo case x in; git push
BODIES
check "a multi-line case in a subshell" 2 "$(exit_code "$feat" "(cd $main
case x in
  a) true ;;
  x) git push ;;
esac)")"

finish
