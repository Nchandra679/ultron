#!/usr/bin/env bash
# Feeds every line of guard-bash.cases to scripts/guard-bash.sh as hook JSON.
# Line format: <allow|block>[@branch]<TAB><command>   ("<NL>" in a command = newline)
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
  jq -nc --arg c "$cmd" --arg d "$PWD" '{tool_input:{command:$c},cwd:$d}' \
    | ULTRON_GUARD_BRANCH="$branch" "$guard" >/dev/null 2>&1 || got=$?
  check "$spec: $cmd" "$want" "$got"
done <"$ROOT/tests/guard-bash.cases"

finish
