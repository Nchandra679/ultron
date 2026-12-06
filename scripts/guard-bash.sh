#!/usr/bin/env bash
# PreToolUse hook: block obviously destructive commands. Exit 2 = block, stderr shown to the model.
# HARNESS_HOOK_PROFILE=off disables.
[ "${HARNESS_HOOK_PROFILE:-standard}" = "off" ] && exit 0
cmd=$(jq -r '.tool_input.command // ""' 2>/dev/null)
if echo "$cmd" | grep -Eq 'rm -rf (/|~|\$HOME)( |$)|git push (-f|--force)|curl[^|]*\|[ ]*(ba)?sh|DROP (TABLE|DATABASE)|git reset --hard origin|kubectl delete (ns|namespace)|terraform destroy|git push[^|;]* (main|master)( |$)'; then
  echo "Blocked by ultron guard: potentially destructive command." >&2
  exit 2
fi
exit 0
