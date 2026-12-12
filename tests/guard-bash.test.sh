#!/usr/bin/env bash
# Feeds every line of guard-bash.cases to scripts/guard-bash.sh as hook JSON.
# Line format: <allow|ask|block>[@branch]<TAB><command>   ("<NL>" in a command = newline)
# block = exit 2; ask = exit 0 with a permissionDecision "ask" on stdout; allow = exit 0, no output.
. "$(dirname "$0")/lib.sh"
guard="$ROOT/scripts/guard-bash.sh"

while IFS=$'\t' read -r spec cmd; do
  case "$spec" in '' | '#'*) continue ;; esac
  expect=${spec%%@*}
  branch=feature/x
  [ "$spec" != "$expect" ] && branch=${spec#*@}
  cmd=${cmd//<NL>/$'\n'}
  want=0
  [ "$expect" = block ] && want=2
  got=0
  out=$(jq -nc --arg c "$cmd" --arg d "$PWD" '{tool_input:{command:$c},cwd:$d}' \
    | ULTRON_GUARD_BRANCH="$branch" "$guard" 2>/dev/null) || got=$?
  if [ "$got" -eq 0 ]; then
    case "$out" in *'"permissionDecision":"ask"'*) got=ask ;; esac
  fi
  [ "$expect" = ask ] && want=ask
  check "$spec: $cmd" "$want" "$got"
done <"$ROOT/tests/guard-bash.cases"

finish
