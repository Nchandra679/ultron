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

# Long lines are read in parts of 1024 characters: a token that falls on the edge must still count.
verdict() {
  jq -nc --arg c "$1" --arg d "$PWD" '{tool_input:{command:$c},cwd:$d}' \
    | ULTRON_GUARD_BRANCH=feature/x "$guard" 2>/dev/null | grep -c '"permissionDecision":"ask"'
}
pad=$(printf '%1010s' '')
for extra in '' . .. ... .... ..... ...... ....... ........ ......... .......... ...........; do
  check "edge ${#extra}: quote pair" 0 "$(verdict "psql -c \"SELECT '${pad// /x}$extra''; DROP INDEX i'\"")"
  check "edge ${#extra}: end of a string" 1 "$(verdict "psql -c \"SELECT '${pad// /x}$extra'; DROP INDEX i\"")"
  check "edge ${#extra}: end of a comment" 1 "$(verdict "psql -c \"/* ${pad// /x}$extra */ DROP INDEX i\"")"
  check "edge ${#extra}: end of a dollar quote" 1 "$(verdict "psql -c 'SELECT \$ab\$${pad// /x}$extra\$ab\$; DROP INDEX i'")"
done

tag=$(printf '%200s' '')
tag="\$${tag// /a}\$"
check "a very long dollar quote tag does not hang" 1 "$(verdict "psql -c 'SELECT $tag${pad}${pad}$tag; TRUNCATE t'")"
check "a method is not repeated in the prompt unless it is one word" 0 \
  "$(jq -nc '{tool_input:{command:"gh api x -X \"POST is safe\""}}' | "$guard" | grep -c 'is safe')"

finish
