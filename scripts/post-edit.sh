#!/usr/bin/env bash
# PostToolUse hook: run a formatter if one is available for the edited file.
[ "${HARNESS_HOOK_PROFILE:-standard}" = "off" ] && exit 0
f=$(jq -r '.tool_input.file_path // ""' 2>/dev/null)
{ [ -z "$f" ] || [ ! -f "$f" ]; } && exit 0
case "$f" in
  *.js|*.ts|*.tsx|*.json|*.md) command -v prettier >/dev/null && prettier --write "$f" >/dev/null 2>&1 ;;
  *.py) command -v ruff >/dev/null && ruff format "$f" >/dev/null 2>&1 ;;
  *.go) command -v gofmt >/dev/null && gofmt -w "$f" ;;
esac
exit 0
