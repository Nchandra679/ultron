#!/usr/bin/env bash
# Gate state for the ultron workflow: records when verify / review / security last passed, and
# for which exact state of the code, so "done" and "ready for a PR" can be checked, not just claimed.
#
# State lives in <git dir>/ultron/ (never committed, no .gitignore entry needed). Gates only apply
# in repos set up with /ultron:init (.ultron/project.md exists). ULTRON_GATES=off disables them;
# HARNESS_HOOK_PROFILE=off disables the hook subcommands.
#
# A gate is "fresh" when the fingerprint stored at pass time equals the current one. The
# fingerprint is the git tree of the working directory (tracked + untracked, minus .ultron/ and
# .gitignore'd files), so it changes on any edit and does not change when the same code is committed.
#
# CLI (run by skills):
#   gate.sh status                      table of gates: fresh / stale / missing
#   gate.sh run verify                  run build, lint, test from .ultron/project.md; record on success
#                                       (refused until the user has approved those commands: gate.sh trust)
#   gate.sh trust                       record that the user approved the current build/lint/test commands
#   gate.sh pass verify --manual "why"  record verify when the commands could not be run by the script
#   gate.sh pass review|security        record that the reviewer / security review found no open BLOCKER
#   gate.sh missing                     names of required gates (verify, review) that are not fresh
#   gate.sh plan approve [slug]         record an approved plan for the current branch
#   gate.sh plan skip "reason"          waive the plan for this branch (trivial change)
#   gate.sh plan status
# Hooks (wired in hooks/hooks.json):
#   hook-edit  PostToolUse Edit|Write       marks that this session changed code
#   hook-stop  Stop                         blocks finishing while edited code is not verified
#   hook-plan  PreToolUse Edit|Write|MultiEdit  asks when `require-plan: on` and no plan is approved
#   hook-state PreToolUse Edit|Write|MultiEdit  asks before a write into .git/ultron (gate records)

SELF=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")
REQUIRED="verify review"

die() {
  echo "gate: $*" >&2
  exit 1
}

# setup <dir> <any|enabled>: sets ROOT and GD. "enabled" also requires .ultron/project.md.
setup() {
  ROOT=$(git -C "$1" rev-parse --show-toplevel 2>/dev/null) || return 1
  if [ "$2" = enabled ]; then
    [ "${ULTRON_GATES:-on}" = off ] && return 1
    [ -f "$ROOT/.ultron/project.md" ] || return 1
    [ -L "$ROOT/.ultron" ] || [ -L "$ROOT/.ultron/project.md" ] && return 1
  fi
  GD=$(git -C "$ROOT" rev-parse --absolute-git-dir 2>/dev/null)/ultron
  return 0
}

fingerprint() {
  local tmp idx rc
  local -a paths=(. ':(exclude).ultron')
  idx=$(git -C "$ROOT" rev-parse --absolute-git-dir)/index
  tmp=$(mktemp "${TMPDIR:-/tmp}/ultron-idx.XXXXXX") || return 1
  if [ -f "$idx" ]; then cp "$idx" "$tmp"; else rm -f "$tmp"; fi
  # git add fails when a pathspec, even an exclude, names an ignored directory. If .ultron/ itself
  # is ignored, drop it from the temporary index instead; add then skips it as an ignored path.
  if git -C "$ROOT" check-ignore -q --no-index .ultron 2>/dev/null; then
    paths=(.)
    GIT_INDEX_FILE=$tmp git -C "$ROOT" rm -r -f -q --cached --ignore-unmatch -- .ultron >/dev/null 2>&1 \
      || { rm -f "$tmp"; return 1; }
  fi
  (cd "$ROOT" && GIT_INDEX_FILE=$tmp git add -A -- "${paths[@]}" >/dev/null 2>&1 \
    && GIT_INDEX_FILE=$tmp git write-tree 2>/dev/null)
  rc=$?
  rm -f "$tmp"
  return $rc
}

gate_fp() { sed -n 1p "$GD/gates/$1" 2>/dev/null; }

record() { # record <gate> <mode> <note>
  local fp
  fp=$(fingerprint) || die "could not fingerprint the working tree"
  mkdir -p "$GD/gates" || die "cannot write $GD"
  printf '%s\n%s\n%s\n%s\n' "$fp" "$(date +%s)" "$2" "$(printf '%s' "$3" | tr '\n' ' ' | cut -c1-200)" >"$GD/gates/$1"
}

# pvalue <key>: value of "- key: value" in .ultron/project.md, backticks stripped.
pvalue() {
  local v
  v=$(grep -E "^[[:space:]]*-[[:space:]]+$1:" "$ROOT/.ultron/project.md" 2>/dev/null | head -1 \
    | sed -E 's/^[^:]*:[[:space:]]*//; s/[[:space:]]+$//')
  v=${v#\`}
  v=${v%\`}
  printf '%s' "$v"
}

safe_key() { printf '%s' "${1:-detached}" | tr -c 'A-Za-z0-9._-' '_'; }

ask_json() {
  jq -nc --arg r "$1" '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"ask",permissionDecisionReason:$r}}'
}

hook_guard() {
  [ "${HARNESS_HOOK_PROFILE:-standard}" = "off" ] && exit 0
  command -v jq >/dev/null 2>&1 || exit 0
}

cmd_status() {
  setup "$PWD" any || die "not in a git repository"
  local cur g fp info state
  cur=$(fingerprint) || die "could not fingerprint the working tree"
  for g in verify review security; do
    fp=$(gate_fp "$g")
    if [ -z "$fp" ]; then
      state=missing
      info=''
    else
      [ "$fp" = "$cur" ] && state=fresh || state=stale
      info="  ($(sed -n 3p "$GD/gates/$g")$(sed -n 4p "$GD/gates/$g" | sed 's/^./: &/'))"
    fi
    printf '%-9s %s%s\n' "$g" "$state" "$info"
  done
}

# sha256_stdin: hex SHA-256 of stdin (shasum on macOS, sha256sum on Linux).
sha256_stdin() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum | cut -d' ' -f1
  else shasum -a 256 | cut -d' ' -f1; fi
}

# cmds_hash: fingerprint of the build/lint/test commands, so a changed project.md needs fresh approval.
cmds_hash() {
  local k
  local h
  h=$(for k in build lint test; do printf '%s=%s\n' "$k" "$(pvalue "$k")"; done | sha256_stdin)
  [ ${#h} -eq 64 ] || return 1 # no usable sha256 tool: fail closed rather than compare empty strings
  printf '%s\n' "$h"
}

cmd_trust() {
  setup "$PWD" any || die "not in a git repository"
  [ -f "$ROOT/.ultron/project.md" ] || die "no .ultron/project.md; run /ultron:init first"
  mkdir -p "$GD" || die "cannot write $GD"
  local h
  h=$(cmds_hash) || die "need sha256sum or shasum to record approval"
  printf '%s\n' "$h" >"$GD/trusted"
  echo "trusted the current build/lint/test commands for this repo."
}

cmd_run() {
  [ "$1" = verify ] || die "only 'verify' can be run; use '$SELF pass <review|security>' for the others"
  setup "$PWD" any || die "not in a git repository"
  [ -f "$ROOT/.ultron/project.md" ] || die "no .ultron/project.md; run /ultron:init first"
  local k c out rc ran=0
  local want
  want=$(cmds_hash) || die "need sha256sum or shasum to check approval"
  if [ "$(cat "$GD/trusted" 2>/dev/null)" != "$want" ]; then
    echo "gate: .ultron/project.md commands have not been approved on this machine (or changed since). They run with your privileges:" >&2
    for k in build lint test; do [ -n "$(pvalue "$k")" ] && echo "  $k: $(pvalue "$k")" >&2; done
    echo "Show them to the user; once they agree run: $SELF trust" >&2
    exit 1
  fi
  for k in build lint test; do
    c=$(pvalue "$k")
    [ -z "$c" ] && continue
    ran=1
    echo "== $k: $c"
    out=$(cd "$ROOT" && bash -c "$c" 2>&1)
    rc=$?
    if [ $rc -ne 0 ]; then
      printf '%s\n' "$out" | tail -40
      echo "FAIL $k (exit $rc). verify not recorded."
      exit 1
    fi
    echo "pass $k"
  done
  if [ $ran -eq 0 ]; then
    echo "No build, lint or test command in .ultron/project.md, so nothing could be run." >&2
    echo "Run the checks yourself, then: $SELF pass verify --manual \"what you ran\"" >&2
    exit 1
  fi
  record verify auto "build/lint/test from project.md"
  echo "verify recorded for the current code."
}

cmd_pass() {
  local g=$1 mode=attested note=''
  shift
  case "$g" in verify | review | security) ;; *) die "unknown gate '$g' (verify, review, security)" ;; esac
  if [ "${1:-}" = --manual ]; then
    mode=manual
    note=${2:-}
  fi
  if [ "$g" = verify ] && [ "$mode" != manual ]; then
    die "verify is recorded by '$SELF run verify'. If the commands cannot be run by the script: '$SELF pass verify --manual \"what you ran\"'"
  fi
  [ "$g" = verify ] && [ -z "$note" ] && die "--manual needs a note saying what you ran"
  setup "$PWD" any || die "not in a git repository"
  record "$g" "$mode" "$note"
  echo "$g recorded for the current code ($mode)."
}

cmd_missing() {
  hook_guard
  setup "$PWD" enabled || exit 0
  local cur g out=''
  cur=$(fingerprint) || exit 0
  for g in $REQUIRED; do
    [ "$(gate_fp "$g")" = "$cur" ] || out="${out:+$out, }$g"
  done
  printf '%s' "$out"
  exit 0
}

cmd_plan() {
  setup "$PWD" any || die "not in a git repository"
  local sub=${1:-status} branch key f
  branch=$(git -C "$ROOT" symbolic-ref --short -q HEAD 2>/dev/null)
  key=$(safe_key "$branch")
  f="$GD/plans/$key"
  case "$sub" in
    approve | skip)
      mkdir -p "$GD/plans" || die "cannot write $GD"
      [ "$sub" = skip ] && [ -z "${2:-}" ] && die "plan skip needs a reason"
      printf '%s\n%s\n%s\n' "$sub" "$(date +%s)" "$(printf '%s' "${2:-}" | tr '\n' ' ' | cut -c1-200)" >"$f"
      echo "plan $sub recorded for branch ${branch:-detached HEAD}."
      ;;
    status)
      if [ -f "$f" ]; then echo "branch ${branch:-detached HEAD}: plan $(sed -n 1p "$f") $(sed -n 3p "$f")"; else echo "branch ${branch:-detached HEAD}: no approved plan"; fi
      ;;
    *) die "usage: plan approve [slug] | plan skip \"reason\" | plan status" ;;
  esac
}

# --- hooks ---

hook_edit() {
  hook_guard
  local input f sid
  input=$(cat)
  f=$(printf '%s' "$input" | jq -r '.tool_input.file_path // ""' 2>/dev/null)
  case "$f" in */.ultron/* | *.md | *.markdown) exit 0 ;; esac
  sid=$(safe_key "$(printf '%s' "$input" | jq -r '.session_id // ""' 2>/dev/null)")
  setup "$(printf '%s' "$input" | jq -r '.cwd // ""' 2>/dev/null)" enabled || exit 0
  mkdir -p "$GD/edited" 2>/dev/null || exit 0
  : >"$GD/edited/$sid"
  find "$GD/edited" -type f -mtime +7 -exec rm -f {} + 2>/dev/null
  exit 0
}

hook_stop() {
  hook_guard
  local input sid cur
  input=$(cat)
  # Already continuing because of a stop hook: do not loop.
  [ "$(printf '%s' "$input" | jq -r '.stop_hook_active // false' 2>/dev/null)" = true ] && exit 0
  sid=$(safe_key "$(printf '%s' "$input" | jq -r '.session_id // ""' 2>/dev/null)")
  setup "$(printf '%s' "$input" | jq -r '.cwd // ""' 2>/dev/null)" enabled || exit 0
  [ -f "$GD/edited/$sid" ] || exit 0
  cur=$(fingerprint) || exit 0
  [ "$(gate_fp verify)" = "$cur" ] && exit 0
  jq -nc --arg r "ultron gate: code was edited in this session and verify has not passed on its current state. Run '$SELF run verify' (or the verify skill) and report the result before finishing. If the project has no runnable checks, run them by hand and record '$SELF pass verify --manual \"what you ran\"'. If nothing needs verifying, say so." \
    '{decision:"block",reason:$r}'
  exit 0
}

hook_plan() {
  hook_guard
  local input f branch key
  input=$(cat)
  setup "$(printf '%s' "$input" | jq -r '.cwd // ""' 2>/dev/null)" enabled || exit 0
  [ "$(pvalue require-plan)" = on ] || exit 0
  f=$(printf '%s' "$input" | jq -r '.tool_input.file_path // ""' 2>/dev/null)
  case "$f" in */.ultron/* | *.md | *.markdown) exit 0 ;; esac
  branch=$(git -C "$ROOT" symbolic-ref --short -q HEAD 2>/dev/null)
  key=$(safe_key "$branch")
  [ -f "$GD/plans/$key" ] && exit 0
  ask_json "ultron: no approved plan for branch '$key' and require-plan is on in .ultron/project.md. Use /ultron:plan and get it approved (it records '$SELF plan approve'), or approve this edit to continue."
  exit 0
}

hook_state() {
  hook_guard
  local f
  f=$(jq -r '.tool_input.file_path // ""' 2>/dev/null)
  case "$f" in
    */.git/ultron/*) ask_json "ultron: this edit writes a gate or approval record (.git/ultron). Those are written by gate.sh; approve only if you intend to change them by hand." ;;
  esac
  exit 0
}

case "${1:-}" in
  status) cmd_status ;;
  fingerprint) setup "$PWD" any && fingerprint ;;
  run) shift; cmd_run "${1:-}" ;;
  pass) shift; cmd_pass "${1:-}" "${@:2}" ;;
  missing) cmd_missing ;;
  trust) cmd_trust ;;
  plan) shift; cmd_plan "$@" ;;
  hook-edit) hook_edit ;;
  hook-stop) hook_stop ;;
  hook-plan) hook_plan ;;
  hook-state) hook_state ;;
  *) sed -n '2,/^$/p' "$SELF" | sed 's/^# \{0,1\}//' >&2; exit 2 ;;
esac
