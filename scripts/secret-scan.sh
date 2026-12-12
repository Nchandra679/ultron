#!/usr/bin/env bash
# Secret scanner hook. Exit 2 shows stderr to the model.
#   PreToolUse  (Write|Edit|MultiEdit): scans the content about to be written, so the secret
#                                       never reaches disk.
#   PostToolUse (Edit|Write):           scans the file as saved (backstop).
# HARNESS_HOOK_PROFILE=off disables.
[ "${HARNESS_HOOK_PROFILE:-standard}" = "off" ] && exit 0
command -v jq >/dev/null 2>&1 || exit 0

input=$(cat)
event=$(printf '%s' "$input" | jq -r '.hook_event_name // ""' 2>/dev/null)
f=$(printf '%s' "$input" | jq -r '.tool_input.file_path // ""' 2>/dev/null)

case "$f" in *.example | *.sample | *.lock | *.lockb) exit 0 ;; esac

if [ "$event" = "PreToolUse" ]; then
  text=$(printf '%s' "$input" | jq -r '
    [.tool_input.content, .tool_input.new_string, (.tool_input.edits[]?.new_string)]
    | map(select(. != null)) | join("\n")' 2>/dev/null)
  where="the content for ${f:-this file}"
else
  { [ -z "$f" ] || [ ! -f "$f" ]; } && exit 0
  text=$(cat "$f" 2>/dev/null)
  where="$f"
fi
[ -z "$text" ] && exit 0

# Well-known credential formats.
providers='AKIA[0-9A-Z]{16}'
providers="$providers|-----BEGIN [A-Z ]*PRIVATE KEY-----"
providers="$providers|gh[pousr]_[A-Za-z0-9]{36}|github_pat_[A-Za-z0-9_]{22,}"
providers="$providers|sk-[A-Za-z0-9_-]{32,}"
providers="$providers|xox[baprs]-[A-Za-z0-9-]{10,}"
providers="$providers|AIza[0-9A-Za-z_-]{35}"
providers="$providers|[sr]k_live_[0-9A-Za-z]{24,}"
providers="$providers|eyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}"
providers="$providers|AccountKey=[A-Za-z0-9+/=]{40,}"

# password/secret/token/api key assigned a long quoted literal. A bare "pass" only counts at the
# start of a name (pass, db_pass), so words like "bypass" are not matched.
assign='((^|[^A-Za-z0-9])pass|pass(word|wd)|secret|api[_-]?key|access[_-]?key|auth[_-]?token|token)["'"'"']?[[:space:]]*[:=][[:space:]]*["'"'"'][^"'"'"'[:space:]]{12,}["'"'"']'

# Checked against the quoted value only (not the rest of the line): obvious placeholders and
# lookups are not secrets.
placeholder='your[_-]|example|placeholder|changeme|change[_-]me|x{6,}|\*{4,}|\.\.\.|<[A-Za-z0-9_ -]+>|\$\{|\$[A-Z_]+|process\.env|os\.environ|getenv|secrets\.'

# A value made only of letters joined by . - _ is an identifier or message key
# ("meta-csrf-token-name", "auth.token.expired"), not a secret.
identifier='^[A-Za-z]+([._-][A-Za-z]+)+["'"'"']$'

# assignment_hit: print the first assignment fragment whose value is not a placeholder or identifier.
assignment_hit() {
  local frag val
  while IFS= read -r frag; do
    val=${frag#*[\"\']}
    printf '%s' "$val" | grep -Eiq "$placeholder" && continue
    printf '%s' "$val" | grep -Eq "$identifier" && continue
    printf '%s' "$frag"
    return 0
  done < <(printf '%s\n' "$text" | grep -Eoi "$assign")
  return 0
}

hit=$(printf '%s\n' "$text" | grep -E "$providers" | grep -Eiv 'AKIAIOSFODNN7EXAMPLE' | head -1)
if [ -z "$hit" ]; then
  case "$f" in
    *.md | *.markdown | *.rst | *.txt.example) ;; # docs are full of example assignments
    *) hit=$(assignment_hit) ;;
  esac
fi

if [ -n "$hit" ]; then
  echo "ultron: possible secret in $where. Remove it, use env vars/secret manager, and rotate it if real." >&2
  exit 2
fi
exit 0
