#!/usr/bin/env bash
# Tests scripts/post-edit.sh using stub formatters on PATH.
. "$(dirname "$0")/lib.sh"
hook="$ROOT/scripts/post-edit.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bin"

for tool in prettier ruff gofmt; do
  printf '#!/bin/sh\necho "$0 $*" >> "%s/calls"\n' "$tmp" >"$tmp/bin/$tool"
  chmod +x "$tmp/bin/$tool"
done

# run <name> <file> [env...]  -> prints formatter calls recorded
run() {
  : >"$tmp/calls"
  jq -nc --arg f "$1" '{tool_input:{file_path:$f}}' | env PATH="$tmp/bin:$PATH" "${@:2}" "$hook" >/dev/null 2>&1
  echo $?
}

touch "$tmp/a.ts" "$tmp/a.py" "$tmp/a.go" "$tmp/a.txt"

check "ts exits 0" 0 "$(run "$tmp/a.ts")"
grep -q prettier "$tmp/calls" && check "ts runs prettier" 0 0 || check "ts runs prettier" 0 1

check "py exits 0" 0 "$(run "$tmp/a.py")"
grep -q 'ruff format' "$tmp/calls" && check "py runs ruff" 0 0 || check "py runs ruff" 0 1

check "go exits 0" 0 "$(run "$tmp/a.go")"
grep -q 'gofmt -w' "$tmp/calls" && check "go runs gofmt" 0 0 || check "go runs gofmt" 0 1

check "txt exits 0" 0 "$(run "$tmp/a.txt")"
[ -s "$tmp/calls" ] && check "txt runs no formatter" 0 1 || check "txt runs no formatter" 0 0

check "missing file exits 0" 0 "$(run "$tmp/nope.ts")"
[ -s "$tmp/calls" ] && check "missing file runs no formatter" 0 1 || check "missing file runs no formatter" 0 0

check "profile off exits 0" 0 "$(run "$tmp/a.ts" HARNESS_HOOK_PROFILE=off)"
[ -s "$tmp/calls" ] && check "profile off runs no formatter" 0 1 || check "profile off runs no formatter" 0 0

finish
