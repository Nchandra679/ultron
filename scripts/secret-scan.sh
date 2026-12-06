#!/usr/bin/env bash
# PostToolUse hook: exit 2 shows stderr to the model if an edited file looks like it contains a secret.
[ "${HARNESS_HOOK_PROFILE:-standard}" = "off" ] && exit 0
f=$(jq -r '.tool_input.file_path // ""' 2>/dev/null)
{ [ -z "$f" ] || [ ! -f "$f" ]; } && exit 0
case "$f" in *.md|*.example|*.sample|*.lock) exit 0 ;; esac
if grep -Eq 'AKIA[0-9A-Z]{16}|-----BEGIN [A-Z ]*PRIVATE KEY-----|ghp_[A-Za-z0-9]{36}|sk-[A-Za-z0-9_-]{32,}|xox[baprs]-[A-Za-z0-9-]{10,}' "$f" 2>/dev/null; then
  echo "ultron: possible secret in $f. Remove it, use env vars/secret manager, and rotate it if real." >&2
  exit 2
fi
exit 0
