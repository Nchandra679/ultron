#!/usr/bin/env bash
# SessionStart hook: load .ultron/project.md into the session so skills know the build/test/deploy
# commands without being told to go and read the file. Prints hook JSON on stdout.
#   - empty template lines (`- build:`) are stripped; the output is capped at MAX chars
#   - if the file is missing or still the empty template, adds a one-line nudge to run /ultron:init
#   - silent outside a git repo; never fails the session
# HARNESS_HOOK_PROFILE=off disables.
[ "${HARNESS_HOOK_PROFILE:-standard}" = "off" ] && exit 0
command -v jq >/dev/null 2>&1 || exit 0

MAX=3000

input=$(cat)
cwd=$(printf '%s' "$input" | jq -r '.cwd // ""' 2>/dev/null)
[ -z "$cwd" ] && cwd=$PWD
root=$(git -C "$cwd" rev-parse --show-toplevel 2>/dev/null) || exit 0
file="$root/.ultron/project.md"

emit() {
  jq -nc --arg c "$1" '{hookSpecificOutput:{hookEventName:"SessionStart",additionalContext:$c}}'
}

nudge="ultron: no project config in .ultron/project.md. Run /ultron:init to detect the build, test, lint and deploy commands and create it."

[ -f "$file" ] || { emit "$nudge"; exit 0; }

# Keep headings that still have content, bullets that have a value, and any prose; drop the rest.
body=$(awk '
  /^[[:space:]]*<!--.*-->[[:space:]]*$/ { next }
  /^[[:space:]]*$/ { next }
  /^##/ { hdr = $0; next }
  /^#/ { print; next }
  /^[[:space:]]*[-*][[:space:]]+[^:]+:[[:space:]]*$/ { next }
  { if (hdr != "") { print hdr; hdr = "" } print }
' "$file")

# "Filled" means at least one `- key: value` bullet.
if ! printf '%s\n' "$body" | grep -Eq '^[[:space:]]*[-*][[:space:]]+[^:]+:[[:space:]]*[^[:space:]]'; then
  emit "$nudge"
  exit 0
fi

if [ "${#body}" -gt "$MAX" ]; then
  body="$(printf '%s' "$body" | head -c "$MAX")
[ultron: .ultron/project.md truncated at $MAX chars]"
fi

emit "ultron project config (.ultron/project.md):
$body"
exit 0
