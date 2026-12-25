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
#   gate.sh trust <id>                  record that the user approved the current build/lint/test commands,
#                                       and lint-fast/typecheck if set (those run after every edit). The id
#                                       is printed with the commands; refused if they changed since
#   gate.sh commands                    list the commands an approval would cover, and their id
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
#   hook-state PreToolUse Edit|Write|MultiEdit  asks before a write into a git directory (gate records)
#   hook-check called by post-edit.sh after formatting: runs the approved lint-fast and typecheck
#              commands and exits 2 with their output on failure. ULTRON_FAST_CHECKS=off disables it.

SELF=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")
REQUIRED="verify review"
NO_CONFIG="no usable .ultron/project.md in a git repository here (missing, or a symbolic link); run /ultron:init first"
FAST="lint-fast typecheck" # project.md fields run after every edit

die() {
  echo "gate: $*" >&2
  exit 1
}

# setup <dir> <any|configured|enabled>: sets ROOT, GD and PM (the text of project.md, read once so
# that the commands checked against the approval are the ones that run). "configured" also requires
# .ultron/project.md; "enabled" also requires that gates are not switched off.
# The .git test: a cloned repo can contain a folder that git takes for a bare repository, with its own
# ultron/trusted file, and so approve its own commands. Such a folder cannot contain .git.
setup() {
  ROOT=$(git -C "$1" rev-parse --show-toplevel 2>/dev/null) || return 1
  [ -e "$ROOT/.git" ] || [ -n "${GIT_DIR:-}" ] || return 1
  if [ "$2" != any ]; then
    [ "$2" = enabled ] && [ "${ULTRON_GATES:-on}" = off ] && return 1
    [ -f "$ROOT/.ultron/project.md" ] || return 1
    [ -L "$ROOT/.ultron" ] || [ -L "$ROOT/.ultron/project.md" ] && return 1
  fi
  GD=$(git -C "$ROOT" rev-parse --absolute-git-dir 2>/dev/null)/ultron
  PM=$(cat "$ROOT/.ultron/project.md" 2>/dev/null | tr -d '\000')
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
  v=$(printf '%s\n' "$PM" | grep -E "^[[:space:]]*-[[:space:]]+$1:" 2>/dev/null | head -1 \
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

# cmds_hash: fingerprint of the commands, so a changed project.md needs fresh approval. The fast checks
# count only when set, so approvals recorded before those fields existed stay valid without them. With
# them the git directory counts too, so a repo cannot ship a ready-made approval for its own commands.
cmds_hash() {
  local k v h
  h=$({
    for k in build lint test; do printf '%s=%s\n' "$k" "$(pvalue "$k")"; done
    for k in $FAST; do v=$(pvalue "$k"); [ -n "$v" ] && printf '%s=%s\n' "$k" "$v"; done
    [ -n "$(pvalue lint-fast)$(pvalue typecheck)" ] && printf 'dir=%s\n' "$GD"
  } | sha256_stdin)
  [ ${#h} -eq 64 ] || return 1 # no usable sha256 tool: fail closed rather than compare empty strings
  printf '%s\n' "$h"
}

# hidden_chars: succeeds when stdin has characters that can make a command look like another one:
# control characters, unusual spaces, and zero-width, filler, line-separator, bidi or tag marks.
hidden_chars() {
  LC_ALL=C tr '\001-\010\013-\037\177' '\001' | LC_ALL=C grep -Eq $'\001|\342\200[\200-\217\250-\257]|\342\201[\237-\257]|\342\240\200|\343\200\200|\341\205[\237\240]|\357\276\240|\357\273\277|\302[\200-\240\255]|\330\234|\341\240\216|\343\205\244|\363\240[\200-\207]'
}

# list_cmds: the commands an approval covers, one per line.
list_cmds() {
  local k v
  for k in build lint test; do v=$(pvalue "$k"); [ -n "$v" ] && echo "  $k: $v"; done
  for k in $FAST; do v=$(pvalue "$k"); [ -n "$v" ] && echo "  $k (after every edit): $v"; done
  return 0
}

cmd_trust() {
  setup "$PWD" configured || die "$NO_CONFIG"
  mkdir -p "$GD" || die "cannot write $GD"
  local h
  h=$(cmds_hash) || die "need sha256sum or shasum to record approval"
  [ -n "${1:-}" ] || die "trust needs the id of the commands the user saw. Show them to the user with: $SELF commands"
  [ "$1" != "$h" ] && die "the commands are not the ones with that id (changed, or another folder). Show the user the current ones: $SELF commands"
  list_cmds | hidden_chars && die "a command in .ultron/project.md contains control or invisible characters; remove them first"
  printf '%s\n' "$h" >"$GD/trusted"
  echo "trusted the current commands for this repo:"
  list_cmds
}

cmd_commands() {
  setup "$PWD" configured || die "$NO_CONFIG"
  echo "$ROOT:"
  list_cmds | LC_ALL=C tr -d '\001-\010\013-\037\177'
  echo "id: $(cmds_hash)"
}

cmd_run() {
  [ "$1" = verify ] || die "only 'verify' can be run; use '$SELF pass <review|security>' for the others"
  setup "$PWD" configured || die "$NO_CONFIG"
  local k c out rc ran=0
  local want
  want=$(cmds_hash) || die "need sha256sum or shasum to check approval"
  if [ "$(cat "$GD/trusted" 2>/dev/null)" != "$want" ]; then
    echo "gate: .ultron/project.md commands have not been approved on this machine (or changed since). They run with your privileges:" >&2
    list_cmds >&2
    echo "Show them to the user; once they agree run: $SELF trust $want" >&2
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

# in_gitdir <absolute path>: is the file inside a git directory, once symlinks are followed? A repo can
# contain a link to its own .git/ultron, so the name alone does not tell.
in_gitdir() {
  local p=$1 l n=0
  while [ -L "$p" ] && [ $n -lt 20 ]; do
    l=$(readlink "$p")
    case "$l" in /*) p=$l ;; *) p=${p%/*}/$l ;; esac
    n=$((n + 1))
  done
  p=${p%/*}
  while [ -n "$p" ] && [ ! -d "$p" ]; do
    if [ -L "$p" ]; then
      [ "${2:-0}" -lt 20 ] || return 0
      in_gitdir "$p" $((${2:-0} + 1))
      return
    fi
    p=${p%/*}
  done
  p=$(cd -P -- "${p:-/}" 2>/dev/null && pwd -P) || return 0
  while [ -n "$p" ]; do
    [ -f "$p/HEAD" ] && { [ -d "$p/objects" ] || [ -f "$p/commondir" ]; } && return 0
    p=${p%/*}
  done
  return 1
}

hook_state() {
  hook_guard
  local input f r
  input=$(cat)
  f=$(printf '%s' "$input" | jq -r '.tool_input.file_path // ""' 2>/dev/null)
  [ -z "$f" ] && exit 0
  case "$f" in /*) ;; *) f="$(printf '%s' "$input" | jq -r '.cwd // ""' 2>/dev/null)/$f" ;; esac
  # The name counts too: a fake git directory can be filled in before it looks like one, and a .git
  # file can point to it.
  case "$(printf '%s' "$f/" | tr '[:upper:]' '[:lower:]')" in */.git/* | */ultron/trusted/) r=1 ;; *) r=0 ;; esac
  { [ $r -eq 1 ] || in_gitdir "$f"; } && ask_json "ultron: this edit writes inside a git directory, which holds ultron's gate and approval records (.git/ultron) and git's own config and hooks. Approve only if you intend to change them by hand."
  exit 0
}

# run_limited <seconds> <output file> <command>: run a command from ROOT, return its exit code. At
# the time limit, kill it and set TIMED_OUT=1. Its children are killed either way. There is no timeout(1) on macOS, so job control
# gives the command its own process group. Output goes to a file: a leftover child cannot hold a pipe.
run_limited() {
  local pid end rc
  TIMED_OUT=0
  CHECK_OUT=$2
  set -m
  (cd "$ROOT" && exec bash -c "$3") >"$2" 2>&1 </dev/null &
  pid=$!
  set +m
  CHECK_PID=$pid
  trap 'kill -KILL -- "-$CHECK_PID" 2>/dev/null; rm -f "$CHECK_OUT"; exit 143' TERM INT HUP
  end=$((SECONDS + $1 + 1)) # SECONDS is whole seconds: never stop early
  while kill -0 "$pid" 2>/dev/null; do
    if [ "$SECONDS" -ge "$end" ]; then
      kill -TERM -- "-$pid" 2>/dev/null
      sleep 0.5
      kill -KILL -- "-$pid" 2>/dev/null
      wait "$pid" 2>/dev/null
      trap - TERM INT HUP
      TIMED_OUT=1
      return 1
    fi
    sleep 0.1
  done
  wait "$pid" 2>/dev/null
  rc=$?
  kill -KILL -- "-$pid" 2>/dev/null
  trap - TERM INT HUP
  return $rc
}

# trim_output <file>: the first 40 lines, at most 3000 bytes, without control characters.
trim_output() {
  local n
  head -c 65536 "$1" | LC_ALL=C sed $'s/\033\\[[0-9;?]*[A-Za-z]//g' | LC_ALL=C tr -d '\000-\010\013-\037\177' | head -40 | head -c 3000
  echo
  n=$(wc -l <"$1" | tr -d ' ')
  if [ "$n" -gt 40 ] || [ "$(wc -c <"$1")" -gt 3000 ]; then echo "(output trimmed; $n lines in total)"; fi
}

hook_check() {
  hook_guard
  [ "${ULTRON_FAST_CHECKS:-on}" = off ] && exit 0
  local input f d top rel k c h sid limit out rc failed=0
  input=$(cat)
  # The repo is the one the file is in, which can be another worktree than the session's folder.
  # That repo's own approval applies. Find it by looking for .git, and start git only from there: a
  # cloned repo can contain a folder that git takes for a bare repository, whose config runs commands.
  f=$(printf '%s' "$input" | jq -r '.tool_input.file_path // ""' 2>/dev/null)
  case "$f" in /*) ;; *) exit 0 ;; esac
  d=$(cd -- "${f%/*}/" 2>/dev/null && pwd -P) || exit 0
  [ -f "$d/${f##*/}" ] || exit 0
  top=$d
  while [ ! -e "$top/.git" ]; do
    [ -n "$top" ] || exit 0
    top=${top%/*}
  done
  setup "${top:-/}" configured || exit 0
  [ "$ROOT" -ef "${top:-/}" ] || exit 0
  [ -z "$(pvalue lint-fast)$(pvalue typecheck)" ] && exit 0
  rel=${d#"$top"}/${f##*/}
  rel=${rel#/}
  case "/$rel" in */.ultron/* | */.git/* | *.md | *.markdown | *.rst) exit 0 ;; esac
  git -C "$ROOT" -c core.fsmonitor=false check-ignore -q -- "./$rel" 2>/dev/null && exit 0
  f="$ROOT/$rel"

  # Not approved, or no way to tell: run nothing, and say so once per session and set of commands.
  h=$(cmds_hash) || h=unknown
  if [ "$h" = unknown ] || [ "$(cat "$GD/trusted" 2>/dev/null)" != "$h" ]; then
    sid=$(safe_key "$(printf '%s' "$input" | jq -r '.session_id // ""' 2>/dev/null)")
    [ "$(cat "$GD/fast-notice/$sid" 2>/dev/null)" = "$h" ] && exit 0
    mkdir -p "$GD/fast-notice" 2>/dev/null && printf '%s\n' "$h" 2>/dev/null >"$GD/fast-notice/$sid" || exit 0
    find "$GD/fast-notice" -type f -mtime +7 -exec rm -f {} + 2>/dev/null
    jq -nc --arg r "ultron: the lint-fast/typecheck commands in .ultron/project.md were NOT run, because the user has not approved the current commands on this machine. Show the user these commands from $ROOT exactly, say that the ones marked 'after every edit' run by themselves with their privileges, and only if they agree run, in that folder: '$SELF' trust $h
$(list_cmds)" \
      '{hookSpecificOutput:{hookEventName:"PostToolUse",additionalContext:$r}}'
    exit 0
  fi

  limit=${ULTRON_FAST_CHECKS_TIMEOUT:-30}
  [[ $limit =~ ^[1-9][0-9]{0,2}$ ]] && [ "$limit" -le 250 ] || limit=30
  out=$(mktemp "${TMPDIR:-/tmp}/ultron-check.XXXXXX") || exit 0
  # The path reaches the command only as an environment variable, never as part of the command text.
  export ULTRON_FILE="$f" NO_COLOR=1
  for k in $FAST; do
    c=$(pvalue "$k")
    [ -z "$c" ] && continue
    run_limited "$limit" "$out" "$c" 2>/dev/null # the shell's own "Killed" messages
    rc=$?
    [ $rc -eq 0 ] && continue
    failed=1
    if [ $TIMED_OUT -eq 1 ]; then
      echo "ultron: $k did not finish within ${limit}s and was stopped, so it is not a pass ($c):" >&2
    else
      echo "ultron: $k failed after this edit (exit $rc): $c" >&2
    fi
    trim_output "$out" >&2
  done
  rm -f "$out"
  [ $failed -eq 1 ] && exit 2
  exit 0
}

case "${1:-}" in
  status) cmd_status ;;
  fingerprint) setup "$PWD" any && fingerprint ;;
  run) shift; cmd_run "${1:-}" ;;
  pass) shift; cmd_pass "${1:-}" "${@:2}" ;;
  missing) cmd_missing ;;
  trust) cmd_trust "${2:-}" ;;
  commands) cmd_commands ;;
  plan) shift; cmd_plan "$@" ;;
  hook-edit) hook_edit ;;
  hook-stop) hook_stop ;;
  hook-plan) hook_plan ;;
  hook-state) hook_state ;;
  hook-check) hook_check ;;
  *) sed -n '2,/^$/p' "$SELF" | sed 's/^# \{0,1\}//' >&2; exit 2 ;;
esac
