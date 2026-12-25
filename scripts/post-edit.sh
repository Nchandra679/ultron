#!/usr/bin/env bash
# PostToolUse hook: run a formatter if one is available for the edited file.
# A formatter that fails (usually a syntax error in the file) exits 2 so the model sees why,
# instead of the failure being swallowed. A missing formatter is silently skipped.
# Then run the project's approved fast checks (gate.sh hook-check). They are called from here, not
# registered as a hook of their own, because hooks for one event run in parallel and the checks must
# see the formatted file.
[ "${HARNESS_HOOK_PROFILE:-standard}" = "off" ] && exit 0
command -v jq >/dev/null 2>&1 || exit 0
input=$(cat)
f=$(printf '%s' "$input" | jq -r '.tool_input.file_path // ""' 2>/dev/null)
{ [ -z "$f" ] || [ ! -f "$f" ]; } && exit 0

# fmt <tool> <args...>: run it if installed; show its output (first lines) when it fails.
fmt() {
  local tool=$1 out
  command -v "$tool" >/dev/null 2>&1 || return 0
  if ! out=$("$@" 2>&1); then
    echo "ultron: $tool failed on $f (check for a syntax error):" >&2
    printf '%s\n' "$out" | head -15 >&2
    exit 2
  fi
}

case "$f" in
  *.js | *.jsx | *.ts | *.tsx | *.json | *.md) fmt prettier --write "$f" ;;
  *.py) fmt ruff format "$f" ;;
  *.go) fmt gofmt -w "$f" ;;
  *.rs) fmt rustfmt "$f" ;;
  *.sh) fmt shfmt -w "$f" ;;
  *.tf | *.tfvars) fmt terraform fmt "$f" ;;
esac
exec "$(dirname "${BASH_SOURCE[0]}")/gate.sh" hook-check <<<"$input"
