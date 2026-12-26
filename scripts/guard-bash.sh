#!/usr/bin/env bash
# PreToolUse hook: block obviously destructive commands. Exit 2 = block, stderr shown to the model.
# HARNESS_HOOK_PROFILE=off disables.
#
# The command is split into shell words and segments (on ; && || | & newline, parentheses and
# backticks) with quotes honoured, so text that is only quoted, echoed or in a heredoc/comment
# is not treated as a command. Each segment is then checked by its command word and flags.
# It also looks inside `bash -c '...'` and `eval`. This is a safety net, not a security
# boundary: variables, aliases, scripts and other indirection can still get around it.
#
# Two outcomes: `block` (exit 2) for destructive commands, and `ask` (exit 0 plus a
# permissionDecision "ask" so the user is prompted) for outward-facing commands the standards say
# need approval (push, writing to a PR or issue, tag, publish, deploy, --no-verify) and for SQL that
# drops or empties something. Block wins over ask.
#
# Test hook: ULTRON_GUARD_BRANCH overrides the current-branch lookup (used by tests/).
[ "${HARNESS_HOOK_PROFILE:-standard}" = "off" ] && exit 0
command -v jq >/dev/null 2>&1 || exit 0 # session-start.sh warns the user once

input=$(cat)
cmd=$(printf '%s' "$input" | jq -r '.tool_input.command // ""' 2>/dev/null)
cwd=$(printf '%s' "$input" | jq -r '.cwd // ""' 2>/dev/null)
[ -z "$cmd" ] && exit 0

block() {
  echo "Blocked by ultron guard: $1. Ask the user to run it, or set HARNESS_HOOK_PROFILE=off." >&2
  exit 2
}

# ask <what>: remember the first reason to prompt the user; emitted at the end unless a block fires.
ASK_REASON=''
GATE_DIR=''
ask() {
  case "; $ASK_REASON;" in *"; $1;"*) ;; *) ASK_REASON="${ASK_REASON:+$ASK_REASON; }$1" ;; esac
  return 0
}
# ask_gates <dir>: the final prompt also names stale gates for the repo at <dir> (first one wins).
ask_gates() {
  [ -z "$GATE_DIR" ] && GATE_DIR=$1
  return 0
}
GUARD_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

# gate_sub_ask <subcommand> [arg]: gate.sh subcommands that record an approval or attestation need the user's OK.
gate_sub_ask() {
  local list id
  case "$1" in
    trust)
      list=$(cd "$GUARD_CWD" 2>/dev/null && "$GUARD_DIR/gate.sh" commands 2>/dev/null)
      # The list is read before the command runs. Only an id that matches it ties the approval to
      # what is shown: the command may change project.md or folder before trust runs.
      id=$(printf '%s\n' "$list" | sed -n 's/^id: //p')
      if [ -n "$id" ] && [ "${2:-}" = "$id" ]; then
        ask "gate.sh trust (approves running these project.md commands with your privileges: $list)"
      else
        ask "gate.sh trust (WARNING: its id does not match the commands readable now, so what it would approve cannot be shown. Deny it and run 'gate.sh trust <id>' on its own, with the id from 'gate.sh commands')"
      fi
      ;;
    pass) ask "gate.sh pass (records that verify, review or security passed)" ;;
    plan) case "${2:-}" in approve | skip) ask "gate.sh plan $2 (records a plan approval or waiver)" ;; esac ;;
  esac
  return 0
}

# gate_note: " Gates not current ..." when the repo uses ultron gates and the code changed since
# verify/review last passed. Empty otherwise.
gate_note() {
  local g
  g=$(cd "$GATE_DIR" 2>/dev/null &&"$GUARD_DIR/gate.sh" missing 2>/dev/null) || return 0
  [ -n "$g" ] && printf ' Gates not current for this code: %s.' "$g"
  return 0
}

# Directory the command would run in: starts at the hook's cwd and follows `cd`/`pushd` words.
GUARD_CWD=$cwd
# Directory of the git command being checked (GUARD_CWD plus any `git -C <dir>`).
GIT_CTX_DIR=$cwd

# resolve_dir <base> <path>
resolve_dir() {
  case "$2" in
    /*) printf '%s' "$2" ;;
    \~ | \~/*) printf '%s' "$HOME${2#\~}" ;;
    *) printf '%s/%s' "$1" "$2" ;;
  esac
}

# current_branch [dir]  (defaults to GIT_CTX_DIR)
current_branch() {
  local dir=${1:-$GIT_CTX_DIR}
  if [ -n "${ULTRON_GUARD_BRANCH+x}" ]; then
    printf '%s' "$ULTRON_GUARD_BRANCH"
  elif [ -n "$dir" ]; then
    git -C "$dir" symbolic-ref --short -q HEAD 2>/dev/null
  fi
}

# Is this refspec/branch name main or master (any of main, +main, x:main, refs/heads/main)?
# HEAD and @ in the destination position mean the current branch.
is_protected_ref() {
  local r=${1##*:}
  r=${r#+}
  r=${r#refs/heads/}
  case "$r" in
    main | master) return 0 ;;
    HEAD | @) r=$(current_branch); case "$r" in main | master) return 0 ;; esac ;;
  esac
  return 1
}

# Analyze a nested command string without letting its `cd` leak into the caller.
analyze_sub() {
  local saved=$GUARD_CWD
  analyze "$1" "$2"
  GUARD_CWD=$saved
}

is_dangerous_rm_target() {
  local t=$1
  while [ "${#t}" -gt 1 ] && [ "${t%/}" != "$t" ]; do t=${t%/}; done
  # Parent directories themselves (.., ../.., ../*) are dangerous; a named path below one
  # (../build) is an ordinary cleanup.
  [[ $t =~ ^(\.\./)*\.\.$ ]] && return 0
  [[ $t =~ ^(\.\./)+\*$ ]] && return 0
  # The quoted ~ and $HOME are literal: the guard sees the command text before the shell expands it.
  # shellcheck disable=SC2088
  case "$t" in
    / | '/*' | '~' | '~/*' | '$HOME' | '$HOME/*' | '${HOME}' | '${HOME}/*') return 0 ;;
    /bin | /boot | /dev | /etc | /lib | /opt | /sbin | /usr | /var | /System | /Library | \
      /Applications | /Users | /home | /private | /root) return 0 ;;
  esac
  return 1
}

check_rm() {
  local a recursive=0 after_dd=0 t
  local -a targets=()
  for a in "$@"; do
    if [ $after_dd -eq 0 ]; then
      case "$a" in
        --) after_dd=1; continue ;;
        --recursive) recursive=1; continue ;;
        --*) continue ;;
        -?*)
          case "${a#-}" in *[rR]*) recursive=1 ;; esac
          continue
          ;;
      esac
    fi
    targets+=("$a")
  done
  [ $recursive -eq 1 ] || return 0
  for t in "${targets[@]}"; do
    is_dangerous_rm_target "$t" && block "recursive delete of '$t'"
  done
}

check_git_push() {
  local a forced=0 after_dd=0 i=0 n=0
  local -a pos=()
  for a in "$@"; do
    if [ $after_dd -eq 0 ]; then
      case "$a" in
        --) after_dd=1; continue ;;
        --force | --force-with-lease* | --force-if-includes) forced=1; continue ;;
        --mirror) block "git push --mirror" ;;
        --no-v*) ask "git push --no-verify (skips hooks)"; continue ;;
        --tags | --follow-tags) ask "git push of tags"; continue ;;
        --all) block "git push --all (includes protected branches)" ;;
        --*) continue ;;
        -?*)
          case "${a#-}" in *f*) forced=1 ;; esac
          continue
          ;;
      esac
    fi
    case "$a" in +*) forced=1 ;; esac
    pos+=("$a")
  done
  [ $forced -eq 1 ] && block "force push"
  n=${#pos[@]}
  # pos[0] is the remote, the rest are refspecs
  i=1
  while [ $i -lt "$n" ]; do
    is_protected_ref "${pos[$i]}" && block "push to protected branch '${pos[$i]}'"
    case "${pos[$i]}" in refs/tags/* | tag) ask "git push of a tag" ;; esac
    i=$((i + 1))
  done
  if [ "$n" -le 1 ]; then
    local br
    br=$(current_branch)
    is_protected_ref "$br" && block "push of protected branch '$br' (no refspec given)"
  fi
  ask "git push (outward-facing)"
  ask_gates "$GIT_CTX_DIR"
  return 0
}

# git tag creates or changes a tag unless it only lists them.
check_git_tag() {
  local a
  [ $# -eq 0 ] && return 0
  for a in "$@"; do
    case "$a" in
      -l | --list | -n* | --contains | --no-contains | --points-at | --merged | --no-merged | --sort* | -v | --verify) return 0 ;;
    esac
  done
  ask "git tag (creates or changes a tag)"
}

# nonflags <args...>: positional words, skipping the value of -R/--repo.
nonflags() {
  local skip=0 a
  for a in "$@"; do
    if [ $skip -eq 1 ]; then skip=0; continue; fi
    case "$a" in
      -R | --repo) skip=1 ;;
      -*) ;;
      *) printf '%s\n' "$a" ;;
    esac
  done
}

# is_redir <word>: 0 when the word is a redirection, not an argument. REDIR_SKIP is 1 when its target
# is the next word (`> file`).
is_redir() {
  REDIR_SKIP=0
  case "$1" in
    '<<<' | '<' | '>' | '>>' | '<>' | '&>' | '&>>' | [0-9]'<' | [0-9]'>' | [0-9]'>>') REDIR_SKIP=1 ;;
    [\<\>]* | [0-9][\<\>]* | '&>'*) ;;
    *) return 1 ;;
  esac
}

# gh_words <args...>: sets GH_CMD and GH_SUB to gh's command and subcommand, and GH_NEXT to the word
# after them. Like gh, it takes the word after an unknown flag as that flag's value, so
# `gh pr --body x comment 1` is a comment.
gh_words() {
  local a i=0 n=$#
  local -a g=("$@")
  GH_CMD='' GH_SUB='' GH_NEXT=''
  while [ $i -lt "$n" ]; do
    a=${g[$i]}
    i=$((i + 1))
    case "$a" in
      --help | --version | --*=* | -?=*) continue ;;
      --* | -?) i=$((i + 1)); continue ;;
      -*) continue ;;
    esac
    if is_redir "$a"; then i=$((i + REDIR_SKIP)); continue; fi
    a=${a%%[<>]*} # `close>log`
    if [ -z "$GH_CMD" ]; then
      GH_CMD=$a
      [ "$a" = api ] && return 0
    else
      GH_SUB=$a
      GH_NEXT=${g[$i]:-}
      return 0
    fi
  done
}

# check_gh_api <args...>: ask when `gh api` would write. As in gh, the method is the last -X/--method,
# or else POST when there is a field or --input, or else GET. GraphQL always uses POST, so there the
# query text decides: only a mutation writes.
check_gh_api() {
  local a opt v i=0 n=$# dd=0 seen=0 method='' fields=0 input=0 endpoint='' override=0
  local -a g=("$@") queries=()
  local shown
  while [ $i -lt "$n" ]; do
    a=${g[$i]}
    i=$((i + 1))
    opt=''
    if [ $dd -eq 0 ]; then
      case "$a" in
        --) dd=1; continue ;;
        --*=*) opt=${a%%=*}; v=${a#*=} ;;
        --method | --field | --raw-field | --input | --header | --jq | --template | --preview | --cache | --hostname)
          opt=$a
          v=${g[$i]:-}
          i=$((i + 1))
          ;;
        --*) continue ;;
        -?*)
          # a cluster such as -iXPOST: flags without a value, then one that takes the rest or the next word
          a=${a#-}
          while [ -n "$a" ]; do
            case "$a" in
              [XfFHqtp]*)
                opt=-${a:0:1}
                v=${a:1}
                if [ -z "$v" ]; then v=${g[$i]:-}; i=$((i + 1)); else v=${v#=}; fi
                break
                ;;
            esac
            a=${a:1}
          done
          [ -n "$opt" ] || continue
          ;;
      esac
    fi
    case "$opt" in
      '')
        if is_redir "$a"; then i=$((i + REDIR_SKIP)); continue; fi
        [ "$seen" -eq 0 ] && { endpoint=${a%%[<>]*}; seen=1; }
        ;;
      -X | --method) method=${v:-GET} ;;
      -f | -F | --field | --raw-field)
        fields=1
        case "$v" in query=*) queries+=("${v#query=}") ;; esac
        ;;
      --input) input=1 ;;
      -H | --header) case "$v" in *[mM][eE][tT][hH][oO][dD]-[oO][vV][eE][rR][rR][iI][dD][eE]*) override=1 ;; esac ;;
    esac
  done
  # only a plain word is repeated in the prompt, so text in the command cannot pose as advice
  case "$method" in *[!A-Za-z]*) shown='with an unusual method' ;; *) shown=$method ;; esac
  [ $override -eq 1 ] && ask "gh api with a method override header"
  case "$endpoint" in
    graphql | /graphql | graphql\?* | /graphql\?* | api/graphql | /api/graphql | http*/graphql)
      case "$method" in '' | [pP][oO][sS][tT] | [gG][eE][tT] | [hH][eE][aA][dD]) ;; *) ask "gh api $shown (writes to GitHub)" ;; esac
      if [ $input -eq 1 ]; then
        ask "gh api graphql with --input (the guard cannot see whether it is a mutation)"
      elif [ ${#queries[@]} -gt 0 ]; then
        ask_scan "gh api graphql with" graphql 0 "$(printf '%s\n\036\n' "${queries[@]}")"
      fi
      return 0
      ;;
  esac
  case "$method" in
    [gG][eE][tT] | [hH][eE][aA][dD]) ;;
    '') [ $((fields + input)) -gt 0 ] && ask "gh api POST (writes to GitHub: it has fields or --input and no --method GET)" ;;
    *) ask "gh api $shown (writes to GitHub)" ;;
  esac
  return 0
}

check_gh() {
  gh_words "$@"
  # `gh pr review --help` only prints help
  case "$GH_NEXT" in --help | -h) return 0 ;; esac
  case "$GH_CMD $GH_SUB" in
    "api "*)
      # A command cut at an unquoted $(...) is checked when the rest of it is known (see analyze).
      [ "${PARTIAL:-0}" -gt 0 ] && return 0
      local -a rest=()
      local a cut=0
      for a in "$@"; do
        if [ $cut -eq 0 ] && [ "$a" = api ]; then cut=1; else rest+=("$a"); fi
      done
      check_gh_api "${rest[@]}"
      ;;
    "pr merge") ask "gh pr merge" ;;
    "pr create" | "pr new") ask "gh pr create (opens a pull request)"; ask_gates "$GUARD_CWD" ;;
    "pr close" | "pr comment" | "pr edit" | "pr lock" | "pr ready" | "pr reopen" | "pr revert" | "pr review" | \
      "pr unlock" | "pr update-branch") ask "gh pr $GH_SUB (changes a pull request on GitHub)" ;;
    "issue create" | "issue new" | "issue close" | "issue comment" | "issue delete" | "issue edit" | "issue lock" | \
      "issue pin" | "issue reopen" | "issue transfer" | "issue unlock" | "issue unpin")
      ask "gh issue $GH_SUB (writes to an issue on GitHub)"
      ;;
    "issue artifact") case "$GH_NEXT" in create | delete | edit) ask "gh issue artifact $GH_NEXT (writes to an issue on GitHub)" ;; esac ;;
    "issue develop")
      [ "${PARTIAL:-0}" -gt 0 ] && return 0
      local d list=0
      for d in "$@"; do case "$d" in --list | -l) list=1 ;; esac; done
      [ $list -eq 1 ] || ask "gh issue develop (creates a branch on GitHub)"
      ;;
    "release create" | "release delete" | "release edit" | "repo delete") ask "gh $GH_CMD $GH_SUB" ;;
  esac
  return 0
}

check_git() {
  local j=0 n=$# sub=''
  local -a args=("$@")
  GIT_CTX_DIR=$GUARD_CWD
  while [ $j -lt $n ]; do
    case "${args[$j]}" in
      -C)
        [ $((j + 1)) -lt $n ] && GIT_CTX_DIR=$(resolve_dir "$GIT_CTX_DIR" "${args[$((j + 1))]}")
        j=$((j + 2))
        ;;
      -c | --git-dir | --work-tree | --namespace | --exec-path) j=$((j + 2)) ;;
      -*) j=$((j + 1)) ;;
      *) sub=${args[$j]}; break ;;
    esac
  done
  [ -z "$sub" ] && return 0
  local -a rest=("${args[@]:$((j + 1))}")
  local a c hard=0 remote=0
  case "$sub" in
    push) check_git_push "${rest[@]}" ;;
    tag) check_git_tag "${rest[@]}" ;;
    commit)
      local skipv=0
      for a in "${rest[@]}"; do
        if [ $skipv -eq 1 ]; then skipv=0; continue; fi
        case "$a" in
          --no-v*) ask "git commit --no-verify (skips hooks)" ;;
          -m | -F | -C | -c | -t | --message | --file | --author | --date) skipv=1 ;;
          --*) ;;
          # short-flag cluster (-n, -nm, -anm): look only at flags before one that takes a value
          -?*) c=${a#-}; c=${c%%[mFCct]*}; case "$c" in *n*) ask "git commit --no-verify (skips hooks)" ;; esac
               case "${a#-}" in *[mFCct]) skipv=1 ;; esac ;;
        esac
      done
      ;;
    clean)
      local dry=0 force=0
      for a in "${rest[@]}"; do
        case "$a" in
          -n | --dry-run) dry=1 ;;
          --force) force=1 ;;
          -[a-zA-Z]*) case "${a#-}" in *n*) dry=1 ;; esac; case "${a#-}" in *f*) force=1 ;; esac ;;
        esac
      done
      [ $force -eq 1 ] && [ $dry -eq 0 ] && ask "git clean (deletes untracked files)"
      ;;
    reset)
      for a in "${rest[@]}"; do
        case "$a" in
          --hard) hard=1 ;;
          origin | origin/* | upstream | upstream/*) remote=1 ;;
        esac
      done
      [ $hard -eq 1 ] && [ $remote -eq 1 ] && block "git reset --hard to a remote ref"
      ;;
  esac
  return 0
}

first_nonflag() {
  local a
  for a in "$@"; do
    case "$a" in -*) ;; *) printf '%s' "$a"; return ;; esac
  done
}

contains_drop() {
  printf '%s' "$1" | grep -Eqi 'drop[[:space:]]+(table|database|schema)'
}

# scan_text <psql|mysql|sqlite|graphql> <pipe 0|1>: reads statements on stdin and prints one line for
# each kind of risk found. Strings, comments and quoted names are skipped by the rules of that
# language, so words inside them do not count. A line holding only \036 separates independent texts
# (one per command-line word). pipe=1: the text comes from echo/printf, so \n and \t are whitespace.
scan_text() {
  LC_ALL=C awk -v lang="$1" -v pipe="$2" '
    function hit(m) { if (!(m in done)) { done[m] = 1; print m } }
    # End of a statement: a DELETE or UPDATE that never got a WHERE is a risk.
    function endstmt(  d) {
      for (d in pend) if (pend[d] >= 2) hit(verb[d] " without WHERE")
      split("", pend); split("", verb)
      n = 0; depth = 0; prev = ""; want = ""; noexec = 0; alter = 0; sawdo = 0; sawcopy = 0; copyin = 0
    }
    function reset() { endstmt(); st = ""; dolcode = ""; mdelim = ""; mcopy = 0; copywait = 0; first = 1; gseen = 0; gdepth = 0 }
    # One token: an upper-case word, "\"" for a quoted name or string, or a punctuation character.
    function tok(t,  word) {
      word = (t ~ /^[A-Z0-9_$"\200-\377]/)
      if (want != "") {
        if (word || t == ":" || t == "%" || t == "{" || t == "&") {
          if (want == "DROP" && t ~ /^(COLUMN|CONSTRAINT|INDEX|TABLE|DATABASE|SCHEMA|VIEW|PARTITION|PRIMARY|FOREIGN|KEY|CHECK|TRIGGER|FUNCTION|PROCEDURE|TYPE|SEQUENCE|USER|ROLE)$/) hit("DROP " t)
          else if (want == "DROP" && t !~ /^(DEFAULT|NOT|ON|FROM|AS|AND|OR|IS|IN|ORDER|GROUP|LIMIT|ASC|DESC)$/) hit(alter ? "ALTER ... DROP" : "DROP")
          else if (want == "TRUNCATE" && t !~ /^(ON|FROM|AS|AND|OR|IS|IN|ORDER|GROUP|LIMIT|ASC|DESC)$/) hit("TRUNCATE")
        }
        want = ""
      }
      if (word) n++
      # CREATE only defines the body of a trigger or function, and EXPLAIN only plans, unless ANALYZE.
      if (n <= 3 && (t == "CREATE" || t == "EXPLAIN")) noexec = t
      if (noexec == "EXPLAIN" && (t == "ANALYZE" || t == "ANALYSE")) noexec = 0
      if (t == "ALTER") alter = 1
      if (n <= 3 && t == "DO") sawdo = 1
      if (n <= 3 && t == "COPY") sawcopy = 1
      if (lang == "psql" && sawcopy && t == "STDIN" && prev == "FROM") copyin = 1

      # WHERE TRUE and WHERE 1=1 select every row
      if (pend[depth] == 3) pend[depth] = (t == "TRUE" || t ~ /^[0-9]+$/) ? 2 : 0

      if (t == "(") depth++
      else if (t == ")") {
        if (depth > 0) {
          if (pend[depth] >= 2) hit(verb[depth] " without WHERE")
          delete pend[depth]
          depth--
        }
      }
      else if (noexec) { }
      else if (t == "DROP") { if (prev != ".") want = t }
      else if (t == "TRUNCATE") { if (prev !~ /^([.,]|ON|OR|BEFORE|AFTER)$/) want = t }
      else if (t == "DELETE" || t == "UPDATE") {
        if (prev !~ /^([.,]|ON|OR|OF|FOR|KEY|BEFORE|AFTER|INSTEAD)$/) { pend[depth] = 1; verb[depth] = t }
      }
      # privileges and trigger events: GRANT DELETE ON, REVOKE DELETE, INSERT ON
      else if (prev == "DELETE" && (t == "ON" || t == ",")) pend[depth] = 0
      # upserts and MERGE: DO UPDATE SET, THEN UPDATE SET
      else if (prev == "UPDATE" && t == "SET") pend[depth] = 0
      else if (pend[depth] == 1 && ((verb[depth] == "DELETE" && t == "FROM") || (verb[depth] == "UPDATE" && t == "SET"))) pend[depth] = 2
      else if (pend[depth] == 2 && t == "WHERE") pend[depth] = 3
      prev = t
    }
    function quote(c, b) { st = "q"; qc = c; bs = b }
    # Long lines are read through a window: s is the next part and tail[tpos...] the rest. Cutting the
    # front off one long string for every token would take quadratic time.
    function more() { return tpos <= tlen }
    function refill(s) {
      if (length(s) < 128 && more()) { s = s substr(tail, tpos, 1024); tpos += 1024 }
      return s
    }
    # One step towards the end of the open string, comment, dollar-quoted text or psql command. Returns
    # what is left of the window. A match that touches the edge of the window waits for the next part.
    function skip(s,  i, j, e, len, c) {
      len = length(s)
      if (st == "q") {
        i = index(s, qc); j = bs ? index(s, "\\") : 0
        e = (j && (!i || j < i)) ? j : i
        if (!e) return ""
        if (e == len && more()) return substr(s, e)
        if (e == j || substr(s, e + 1, 1) == qc) return substr(s, e + 2)
        st = ""; tok("\"")
        return substr(s, e + 1)
      }
      if (st == "c") {
        i = index(s, "*/")
        j = (lang == "psql") ? index(s, "/*") : 0 # only PostgreSQL nests comments
        if (j && (!i || j < i)) { nest++; return substr(s, j + 2) }
        if (i) { if (--nest == 0) st = ""; return substr(s, i + 2) }
        return more() ? substr(s, len) : ""
      }
      c = (st == "m") ? "\\\\" : dtag
      i = index(s, c)
      if (!i && !more()) return ""
      if (!i && len < length(c)) { s = s substr(tail, tpos, 1024); tpos += 1024; return s }
      if (!i) return substr(s, len - length(c) + 2)
      if (st == "d") tok("\"")
      st = ""
      return substr(s, i + length(c))
    }
    function sql(line,  s, c, c2, w, i) {
      # \copy ends with its line; the data of `\copy t FROM STDIN` follows it
      if (mcopy) { mcopy = 0; w = copyin; endstmt(); st = w ? "copy" : "" }
      if (st == "copy") { if (line == "\\.") st = ""; return }
      tail = line; tlen = length(line); tpos = 1
      s = refill("")
      if (first) {
        # a flag with its value attached: --command=SQL, -cSQL, -NBeSQL
        first = 0
        if (s ~ /^--[A-Za-z-]+=/) sub(/^[^=]*=/, "", s)
        else if (lang == "psql" && s ~ /^-[A-Za-z0-9]+/) sub(/^-[^c]*c/, "", s)
        else if (lang == "mysql" && s ~ /^-[A-Za-z0-9]+/) sub(/^-[^e]*e/, "", s)
      }
      while ((s = refill(s)) != "") {
        if (st != "") { s = skip(s); continue }
        sub(/^[ \t\r\f\v]+/, "", s)
        if (length(s) < 128 && more()) continue
        if (s == "") break
        c = substr(s, 1, 1); c2 = substr(s, 1, 2)
        if (dolcode != "" && index(s, dolcode) == 1) { s = substr(s, length(dolcode) + 1); dolcode = ""; continue }
        if (c2 == "--" && (lang != "mysql" || s ~ /^--([ \t\r]|$)/)) return
        if (c == "#" && lang == "mysql") return
        if (c2 == "/*") {
          # MySQL runs the inside of /*! ... */
          if (lang == "mysql" && s ~ /^\/\*M?!/) { sub(/^\/\*M?![0-9]*/, "", s); continue }
          st = "c"; nest = 1; s = substr(s, 3); continue
        }
        if (c2 == "*/" && lang == "mysql") { s = substr(s, 3); continue }
        if (mdelim != "" && index(s, mdelim) == 1) { endstmt(); s = substr(s, length(mdelim) + 1); continue }
        if (lang == "mysql" && n == 0 && toupper(substr(s, 1, 10)) ~ /^DELIMITER[ \t]/) {
          sub(/^[^ \t]+[ \t]+/, "", s); sub(/[ \t\r].*/, "", s)
          mdelim = (s == ";") ? "" : s
          return
        }
        if (c == "\047") { quote(c, lang == "mysql"); s = substr(s, 2); continue }
        if (c == "\"") { quote(c, lang == "mysql"); s = substr(s, 2); continue }
        if (c == "`" && lang != "psql") { quote(c, 0); s = substr(s, 2); continue }
        if (c == "[" && lang == "sqlite") { quote("]", 0); s = substr(s, 2); continue }
        if (c == "\\") {
          # client commands: \G ends a MySQL statement; a psql one runs to the end of the line or to \\
          if (lang == "psql" && c2 != "\\;" && s !~ /^\\copy/) {
            endstmt(); st = "m"; s = substr(s, 3); continue
          }
          endstmt()
          if (lang == "psql" && c2 != "\\;") { mcopy = 1; s = substr(s, 2) } else s = substr(s, 3)
          continue
        }
        if (c == "." && lang == "sqlite" && n == 0) return
        if (c == ";") { if (copyin) copywait = 1; endstmt(); s = substr(s, 2); continue }
        if (lang == "psql" && match(s, /^\$([A-Za-z_\200-\377][A-Za-z0-9_\200-\377]*)?\$/)) {
          dtag = substr(s, 1, RLENGTH); s = substr(s, RLENGTH + 1)
          # DO $$ ... $$ runs its body now; elsewhere the text is a string or a function definition
          if (sawdo && dolcode == "") { dolcode = dtag; n = 4 } else st = "d"
          continue
        }
        if (match(s, /^[A-Za-z0-9_$\200-\377]+/)) {
          w = substr(s, 1, RLENGTH)
          if (dolcode != "" && (i = index(w, dolcode)) > 1) w = substr(w, 1, i - 1)
          if (mdelim != "" && (i = index(w, mdelim)) > 1) w = substr(w, 1, i - 1)
          s = substr(s, length(w) + 1)
          if (lang == "psql" && (w == "E" || w == "e") && substr(s, 1, 1) == "\047") { quote("\047", 1); s = substr(s, 2); continue }
          tok(toupper(w))
          continue
        }
        tok(c); s = substr(s, 2)
      }
      if (st == "m") st = ""
      if (copywait) { st = "copy"; copywait = 0 }
    }
    # GraphQL: a mutation at the top level writes. Text that does not start like a query may be a file
    # reference or a variable, so it cannot be judged.
    function gql(s,  c, w, i, j) {
      if (length(s) > 8192) { hit("a query the guard cannot read (too long)"); return }
      while (s != "") {
        if (st == "b") {
          i = index(s, "\"\"\"")
          if (!i) return
          st = ""; s = substr(s, i + 3); continue
        }
        if (st == "q") {
          i = index(s, "\""); j = index(s, "\\")
          if (j && (!i || j < i)) { s = substr(s, j + 2); continue }
          st = "" # a GraphQL string ends with its line
          if (!i) return
          s = substr(s, i + 1); continue
        }
        sub(/^[ \t\r,]+/, "", s)
        c = substr(s, 1, 1)
        if (c == "" || c == "#") return
        if (match(s, /^[A-Za-z0-9_$]+/)) {
          w = substr(s, 1, RLENGTH); s = substr(s, RLENGTH + 1)
          if (gdepth == 0 && w == "mutation") hit("a mutation (writes to GitHub)")
          else if (!gseen && w !~ /^(query|subscription|fragment)$/) hit("a query the guard cannot read")
          gseen = 1
          continue
        }
        if (!gseen && c != "{") hit("a query the guard cannot read")
        gseen = 1
        if (c == "{") gdepth++
        if (c == "}" && gdepth > 0) gdepth--
        if (substr(s, 1, 3) == "\"\"\"") { st = "b"; s = substr(s, 4); continue }
        if (c == "\"") st = "q"
        s = substr(s, 2)
      }
    }
    BEGIN { reset() }
    $0 == "\036" { reset(); next }
    {
      if (pipe) gsub(/\\[nrt]/, "\n")
      k = split($0, part, "\n")
      for (p = 1; p <= k; p++) if (lang == "graphql") gql(part[p]); else sql(part[p])
    }
    END { reset() }
  '
}

# ask_scan <reason-prefix> <language> <pipe 0|1> <text>
ask_scan() {
  local l
  while IFS= read -r l; do
    [ -n "$l" ] && ask "$1 $l"
  done < <(printf '%s\n' "$4" | scan_text "$2" "$3")
  return 0
}

# check_sql <client> <pipe 0|1> <text>: ask before SQL that drops or empties something. The cheap word
# test comes first, so ordinary reads start no extra process.
check_sql() {
  local lang
  case "$3" in
    *[dD][rR][oO][pP]* | *[tT][rR][uU][nN][cC][aA][tT][eE]* | *[dD][eE][lL][eE][tT][eE]* | *[uU][pP][dD][aA][tT][eE]*) ;;
    *) return 0 ;;
  esac
  case "$1" in psql) lang=psql ;; mysql | mariadb) lang=mysql ;; sqlite3) lang=sqlite ;; *) return 0 ;; esac
  ask_scan "$1 with" "$lang" "$2" "$3"
}

# check_segment <sep-before> <prev-cmd> <prev-text> <depth> words...
# Sets CS_CMD / CS_TEXT for the next segment's pipe checks. For SQL clients it also reads
# pipe_words, the words of every earlier command in the pipeline (set by analyze).
check_segment() {
  local sep=$1 pcmd=$2 ptext=$3 depth=$4
  shift 4
  local -a w=("$@")
  local i=0 n=${#w[@]} word kw=0 vals pre max=3
  # The first part of a command cut at $(...) is checked again as part of the whole. Not opening
  # eval and bash -c twice keeps many substitutions from taking exponential time.
  [ "${PARTIAL:-0}" -eq 1 ] && max=0
  CS_CMD=''
  CS_TEXT="${w[*]}"

  # skip VAR=val prefixes, shell keywords and wrapper commands (sudo, env, time, ...)
  while [ $i -lt $n ]; do
    word=${w[$i]}
    case "$word" in
      [A-Za-z_]*=*) i=$((i + 1)) ;;
      if | then | elif | else | while | until | do | '{' | '!') i=$((i + 1)); kw=1 ;;
      function) i=$((i + 2)); kw=1 ;; # `function name`, before the body
      sudo | doas | env | command | builtin | nohup | time | exec | nice | ionice | stdbuf | timeout)
        i=$((i + 1))
        # short options of this wrapper that take a value
        case "$word" in
          sudo) vals=CDghpRrtTUu ;; doas) vals=Cu ;; env) vals=CPu ;; timeout) vals=ks ;; nice) vals=n ;;
          ionice) vals=cnpPu ;; stdbuf) vals=eio ;; time) vals=fo ;; exec) vals=a ;; *) vals='-' ;;
        esac
        while [ $i -lt $n ]; do
          case "${w[$i]}" in
            --user | --group | --host | --prompt | --chdir | --chroot | --role | --type | --other-user | --close-from | \
              --command-timeout | --unset | --signal | --kill-after | --adjustment | --class | --classdata | --input | \
              --output | --error | --format) i=$((i + 2)) ;;
            --*) i=$((i + 1)) ;;
            -?*)
              # -iu postgres: the value is the next word only when the letter ends the cluster
              pre=${w[$i]#-}
              pre=${pre%%[$vals]*}
              if [ $((${#pre} + 2)) -eq ${#w[$i]} ]; then i=$((i + 2)); else i=$((i + 1)); fi
              ;;
            - | [A-Za-z_]*=* | [0-9]* | '$()' | '$()'*=*) i=$((i + 1)) ;;
            *) break ;;
          esac
        done
        ;;
      # A $(...) before the command (analyze leaves `$()`) may be a wrapper, assignments or nothing.
      *'$()' | '$()'*=*) i=$((i + 1)) ;;
      *)
        is_redir "$word" || break
        i=$((i + 1 + REDIR_SKIP))
        ;;
    esac
  done
  [ $i -ge $n ] && return 0

  local name=${w[$i]##*/} ka
  name=${name##*'$()'}
  local -a args=("${w[@]:$((i + 1))}")
  CS_CMD=$name

  case "$name" in
    rm) check_rm "${args[@]}" ;;
    gate.sh)
      local -a gw=()
      local gl
      while IFS= read -r gl; do gw+=("$gl"); done < <(nonflags "${args[@]}")
      gate_sub_ask "${gw[0]:-}" "${gw[1]:-}"
      ;;
    git) check_git "${args[@]}" ;;
    cd | pushd)
      local target
      target=$(first_nonflag "${args[@]}")
      case "$target" in
        '') ;;
        -) ;;
        *)
          target=$(resolve_dir "$GUARD_CWD" "$target")
          # After a keyword, a target that can't be found (`do cd "$d"`) keeps the earlier directory,
          # so its branch is still checked.
          if [ $kw -eq 0 ] || [ -d "$target" ]; then GUARD_CWD=$target; fi
          ;;
      esac
      ;;
    terraform | tofu | terragrunt)
      local tsub a
      tsub=$(first_nonflag "${args[@]}")
      [ "$tsub" = destroy ] && block "$name destroy"
      [ "$tsub" = apply ] && ask "$name apply"
      for a in "${args[@]}"; do
        [ "$a" = "-destroy" ] && block "$name apply -destroy"
      done
      ;;
    kubectl | oc)
      for ka in "${args[@]}"; do
        case "$ka" in apply | rollout | replace | patch | scale) ask "$name $ka (changes a cluster)"; break ;; esac
      done
      # After `delete`, the first argument that is not a flag (or a flag's value) is the
      # resource type; only that one is checked, so `delete pod -n ns` is not a namespace delete.
      local seen=0 skip=0 a
      for a in "${args[@]}"; do
        if [ $seen -eq 0 ]; then
          [ "$a" = delete ] && seen=1
          continue
        fi
        if [ $skip -eq 1 ]; then skip=0; continue; fi
        case "$a" in
          -n | --namespace | -f | --filename | -l | --selector | -o | --output | --context | --cluster | --user | --kubeconfig | -s | --server | --field-selector | --grace-period | --timeout)
            skip=1
            continue
            ;;
          -*) continue ;;
        esac
        case ",$a," in
          *,ns,* | *,namespace,* | *,namespaces,*) block "$name delete namespace" ;;
        esac
        break
      done
      ;;
    npm | pnpm | yarn | bun | cargo | poetry)
      [ "$(first_nonflag "${args[@]}")" = publish ] && ask "$name publish"
      ;;
    twine) [ "$(first_nonflag "${args[@]}")" = upload ] && ask "twine upload" ;;
    gem | docker) [ "$(first_nonflag "${args[@]}")" = push ] && ask "$name push" ;;
    helm)
      case "$(first_nonflag "${args[@]}")" in upgrade | install | rollback | uninstall) ask "helm $(first_nonflag "${args[@]}")" ;; esac
      ;;
    fly | flyctl) [ "$(first_nonflag "${args[@]}")" = deploy ] && ask "$name deploy" ;;
    vercel | netlify)
      for ka in "${args[@]}"; do
        case "$ka" in --prod | --production) ask "$name production deploy"; break ;; esac
      done
      ;;
    gh) check_gh "${args[@]}" ;;
    dropdb) block "dropdb" ;;
    psql | mysql | mariadb | sqlite3 | mongosh)
      contains_drop "${args[*]}" && block "$name with DROP statement"
      [ "$sep" = '|' ] && contains_drop "$ptext" && block "DROP statement piped into $name"
      check_sql "$name" 0 "$(printf '%s\n\036\n' "${args[@]}")"
      [ "$sep" = '|' ] && check_sql "$name" 1 "$pipe_words"
      ;;
    sh | bash | zsh | dash | ksh)
      case "$pcmd" in
        curl | wget) [ "$sep" = '|' ] && block "piping $pcmd into $name" ;;
      esac
      local k=0 an=${#args[@]} script=''
      # `bash path/gate.sh trust`: same approval prompt as running gate.sh directly
      local gi gs=0 gsub='' garg=''
      for gi in "${args[@]}"; do
        if [ $gs -eq 1 ]; then gsub=$gi; gs=2; continue; fi
        if [ $gs -eq 2 ]; then garg=$gi; break; fi
        case "${gi##*/}" in gate.sh) gs=1 ;; esac
      done
      [ -n "$gsub" ] && gate_sub_ask "$gsub" "$garg"
      while [ $k -lt "$an" ]; do
        case "${args[$k]}" in
          -*c*)
            case "${args[$k]}" in
              --*) ;;
              *) script=${args[$((k + 1))]}; break ;;
            esac
            ;;
        esac
        k=$((k + 1))
      done
      if [ -n "$script" ]; then
        printf '%s' "$script" | grep -Eq '(\$\(|`)[[:space:]]*(curl|wget)' \
          && block "running downloaded code via $name -c"
        [ "$depth" -lt "$max" ] && analyze_sub "$script" $((depth + 1))
      fi
      # herestring fed to the shell: bash <<< "rm -rf /"
      k=0
      while [ $((k + 1)) -lt "$an" ]; do
        [ "${args[$k]}" = '<<<' ] && [ "$depth" -lt "$max" ] && analyze_sub "${args[$((k + 1))]}" $((depth + 1))
        k=$((k + 1))
      done
      ;;
    eval)
      [ "$depth" -lt "$max" ] && analyze "${args[*]}" $((depth + 1))
      ;;
  esac
  return 0
}

# analyze <command-string> <depth>
analyze() {
  local s=$1 depth=$2
  local -a words=() delims=()
  local cur='' inword=0 q='' i=0 n=${#s} c nx
  local prev_sep='' prev_cmd='' prev_text=''
  # At each open "(": GUARD_CWD (a `cd` in a subshell ends with it) and the case state around it.
  local -a dirs=() states=()
  # cases: open `case` commands. patt: 1 while the next ")" would end a case pattern, not a subshell.
  local cases=0 patt=0 iw
  # pipe_words: the words of the pipeline so far, one text per word plus one per command.
  # pipe_id: number of the current pipeline; pipe_client[id]: the SQL client in it, which reads the
  # heredocs of that pipeline. delim_pipe: the pipeline of each heredoc in delims. delim_raw: 1 when
  # its delimiter was quoted, so the body is literal.
  local pipe_words='' seg_words pipe_id=0 pipe_next=0 dq=0
  local -a pipe_client=() delim_pipe=() delim_raw=()
  # An unquoted $(...) cuts a command in two. Its words so far and its place in the pipeline are kept
  # in these stacks and put back after the ")", so the command is then checked as a whole. sub_text
  # and sub_dl are what the last command inside it printed (its words, and 1 for a download), which
  # becomes part of the outer command.
  local -a o_words=() o_sep=() o_cmd=() o_text=() o_pipe=() o_id=() o_sub=() o_dl=() o_delims=()
  # The text after a ")" is also checked by itself, for commands behind a program the guard does not
  # know (`docker exec $(...) psql ...`). tail_from: index of its first word, or -1. tail_cut: what
  # that word held before the ")". tail_cmd: the command found there.
  local tail_from=-1 tail_cut='' tail_cmd=''
  # PARTIAL: 1 while the first part of a cut command is checked, 2 for text after an earlier ")".
  local saved PARTIAL=0 sub_text='' sub_dl=0 prev_dl=0 top

  flush_word() {
    if [ $inword -eq 1 ]; then
      words+=("$cur")
      cur=''
      inword=0
    fi
  }
  # track_case: does the segment in `words` open or close a `case`?
  track_case() {
    local w
    for w in "${words[@]}"; do
      case "$w" in
        if | then | elif | else | while | until | do | '{' | '!' | time) ;;
        'case') cases=$((cases + 1)); patt=1; return ;;
        'esac') [ $cases -gt 0 ] && cases=$((cases - 1)); patt=0; return ;;
        *) return ;;
      esac
    done
  }
  check_tail() {
    local cwd_before=$GUARD_CWD
    local -a tail
    tail_cmd=''
    [ $tail_from -ge 0 ] || return 0
    tail=("${words[@]:$tail_from}")
    tail_from=-1
    tail[0]=${tail[0]#"$tail_cut"}
    [ -n "${tail[0]}" ] || tail=("${tail[@]:1}")
    [ ${#tail[@]} -gt 0 ] || return 0
    check_segment ';' '' '' "$depth" "${tail[@]}"
    GUARD_CWD=$cwd_before
    tail_cmd=$CS_CMD
    case "$tail_cmd" in curl | wget) sub_dl=1 ;; esac
  }
  end_segment() {
    flush_word
    if [ ${#words[@]} -gt 0 ]; then
      check_tail
      check_segment "$prev_sep" "$prev_cmd" "$prev_text" "$depth" "${words[@]}"
      prev_cmd=$CS_CMD
      prev_text=$CS_TEXT${sub_text:+ $sub_text}
      prev_dl=$sub_dl
      case "$CS_CMD" in
        psql | mysql | mariadb | sqlite3) pipe_client[$pipe_id]=$CS_CMD ;;
        curl | wget) prev_dl=1 ;;
      esac
      track_case
      if [ "$1" = '|' ]; then
        # `echo $(curl ...) | sh` pipes the download too
        [ "$sub_dl" -eq 1 ] && prev_cmd=curl
        [ "$prev_sep" = '|' ] || pipe_words=''
        case "$CS_CMD" in
          grep | egrep | fgrep | rg) ;; # a filter: its arguments are patterns
          *)
            printf -v seg_words '%s\n\036\n' "${words[@]}" "$CS_TEXT" "$sub_text"
            pipe_words+=$seg_words
            ;;
        esac
      fi
      sub_text=''
      sub_dl=0
    fi
    if [ "$1" != '|' ]; then
      pipe_next=$((pipe_next + 1))
      pipe_id=$pipe_next
    fi
    prev_sep=$1
    words=()
  }
  # cut_segment: at an unquoted "$(", check the words so far and save the command and its pipeline.
  cut_segment() {
    local cwd_before=$GUARD_CWD
    flush_word
    printf -v saved '%s\036' "${words[@]}"
    PARTIAL=2
    check_tail
    PARTIAL=1
    check_segment "$prev_sep" "$prev_cmd" "$prev_text" "$depth" "${words[@]}"
    PARTIAL=0
    GUARD_CWD=$cwd_before
    o_sep+=("$prev_sep")
    o_cmd+=("$prev_cmd")
    o_text+=("$prev_text")
    o_pipe+=("$pipe_words")
    o_id+=("$pipe_id")
    o_sub+=("$sub_text")
    o_dl+=("$sub_dl")
    o_delims+=("${#delims[@]}")
    pipe_next=$((pipe_next + 1))
    pipe_id=$pipe_next
    prev_sep=';' prev_cmd='' prev_text='' prev_dl=0 pipe_words='' sub_text='' sub_dl=0
    words=()
  }
  # resume_segment: at the matching ")", go on with the command that cut_segment saved.
  resume_segment() {
    top=$((${#o_sep[@]} - 1))
    sub_text="${o_sub[$top]}${prev_text:+ $prev_text}"
    sub_dl=${o_dl[$top]}
    [ "$prev_dl" -eq 1 ] && sub_dl=1
    prev_sep=${o_sep[$top]}
    prev_cmd=${o_cmd[$top]}
    prev_text=${o_text[$top]}
    pipe_words=${o_pipe[$top]}
    pipe_id=${o_id[$top]}
    # A heredoc opened inside and still waiting for its body ends at the ")": the next lines are commands.
    while [ ${#delims[@]} -gt "${o_delims[$top]}" ]; do
      unset "delims[${#delims[@]} - 1]" "delim_raw[${#delim_raw[@]} - 1]" "delim_pipe[${#delim_pipe[@]} - 1]"
    done
    unset "o_delims[$top]" "o_sep[$top]" "o_cmd[$top]" "o_text[$top]" "o_pipe[$top]" "o_id[$top]" "o_sub[$top]" "o_dl[$top]"
    IFS=$'\036' read -r -d '' -a words <<<"$1"
    unset "words[${#words[@]} - 1]" # the newline that <<< adds
    cur="${words[${#words[@]} - 1]}()"
    unset "words[${#words[@]} - 1]"
    inword=1
    tail_from=${#words[@]}
    tail_cut=$cur
  }
  # Skip heredoc bodies (they are data) unless the receiving command is a shell, in which
  # case the body is analyzed as commands, or a SQL client, in which case it is read as SQL. A body with no terminating delimiter is not
  # skipped (e.g. the `<<` in $((1<<2)) is not a heredoc), so nothing after it goes unchecked.
  skip_heredocs() {
    local d rest line stripped body found start to_shell=0 k=0 client
    case "$prev_cmd" in sh | bash | zsh | dash | ksh) to_shell=1 ;; esac
    case "$tail_cmd" in sh | bash | zsh | dash | ksh) to_shell=1 ;; esac
    for d in "${delims[@]}"; do
      start=$i
      body=''
      found=0
      while [ $((i + 1)) -lt "$n" ]; do
        rest=${s:$((i + 1))}
        line=${rest%%$'\n'*}
        i=$((i + ${#line} + 1))
        stripped=${line#"${line%%[!$'\t']*}"}
        if [ "$stripped" = "$d" ]; then found=1; break; fi
        body+=$line$'\n'
      done
      if [ $found -eq 0 ]; then
        i=$start
        break
      fi
      [ $to_shell -eq 1 ] && [ "$depth" -lt 3 ] && analyze_sub "$body" $((depth + 1))
      client=${pipe_client[${delim_pipe[$k]}]:-}
      # an unquoted delimiter: the shell removes the backslash before $, ` and \, and at a line's end
      if [ "${delim_raw[$k]}" -eq 0 ] && [[ $body == *\\* ]] && { [ -n "$client" ] || [ "$prev_sep" = '|' ]; }; then
        # shellcheck disable=SC2016
        body=$(printf '%s' "$body" | sed -E -e ':a' -e '/(^|[^\\])(\\\\)*\\$/{' -e '$!N' -e 's/\\\n//' -e 'ta' -e '}' -e 's/\\([\\$`])/\1/g')
      fi
      if [ -n "$client" ]; then
        check_sql "$client" 0 "$body"
      elif [ "$prev_sep" = '|' ]; then
        # `cat <<EOF |` with the next command after the body
        pipe_words+=$body$'\n\036\n'
      fi
      k=$((k + 1))
    done
    delims=()
    delim_pipe=()
    delim_raw=()
  }

  # Run the text of a $(...) or `...` found inside double quotes (the shell still executes it).
  # Sets SUBST_END to the index of the closing character, or n when there is none.
  analyze_dq_subst() {
    # Scans by jumping to the next interesting character instead of walking every character:
    # bash 3.2 copies the whole string for each ${s:i:1}, which made long commands very slow.
    local open=$1 t off step pre adv ch qq='' dp=1 body start end
    SUBST_END=$n
    if [ "$open" = '`' ]; then
      start=$((i + 1))
    else
      start=$((i + 2))
    fi
    t=${s:$start}
    off=$start
    while [ -n "$t" ]; do
      if [ "$open" = '`' ]; then
        pre=${t%%[\\\`]*}
      elif [ "$qq" = "'" ]; then
        pre=${t%%\'*}
      elif [ "$qq" = '"' ]; then
        pre=${t%%[\"\\]*}
      else
        pre=${t%%[\'\"\\()]*}
      fi
      adv=${#pre}
      [ "$adv" -ge "${#t}" ] && break
      ch=${t:$adv:1}
      step=$((adv + 1))
      if [ "$open" = '`' ]; then
        if [ "$ch" = '\' ]; then step=$((step + 1)); else SUBST_END=$((off + adv)); break; fi
      elif [ "$qq" = "'" ]; then
        qq=''
      elif [ "$qq" = '"' ]; then
        if [ "$ch" = '\' ]; then step=$((step + 1)); else qq=''; fi
      else
        case "$ch" in
          '\') step=$((step + 1)) ;;
          "'") qq="'" ;;
          '"') qq='"' ;;
          '(') dp=$((dp + 1)) ;;
          ')')
            dp=$((dp - 1))
            if [ $dp -eq 0 ]; then SUBST_END=$((off + adv)); break; fi
            ;;
        esac
      fi
      off=$((off + step))
      t=${t:$step}
    done
    body=${s:$start:$((SUBST_END - start))}
    # a substitution inside this one sets SUBST_END too
    end=$SUBST_END
    [ "$depth" -lt 3 ] && analyze_sub "$body" $((depth + 1))
    SUBST_END=$end
  }

  # Characters that need individual handling outside quotes; everything else is consumed
  # a whole run at a time (see analyze_dq_subst for why).
  local special=$'[\'"\\\\ \t\n;|&()`#<]' rest span

  while [ $i -lt "$n" ]; do
    if [ "$q" = "'" ]; then
      # single quotes: everything up to the closing quote is literal
      rest=${s:$i}
      span=${rest%%\'*}
      cur+=$span
      i=$((i + ${#span}))
      [ $i -lt "$n" ] && q=''
      i=$((i + 1))
      continue
    elif [ "$q" = A ]; then
      # $'...': \' does not close it; \n and \t are whitespace, other escapes are kept roughly
      rest=${s:$i}
      span=${rest%%[\'\\]*}
      cur+=$span
      i=$((i + ${#span}))
      if [ "${s:$i:1}" = '\' ]; then
        nx=${s:$((i + 1)):1}
        case "$nx" in
          n) cur+=$'\n' ;;
          t | r | f | v) cur+=' ' ;;
          [0-7xuUc]) cur+="\\$nx" ;;
          *) cur+=$nx ;;
        esac
        i=$((i + 2))
      else
        q=''
        i=$((i + 1))
      fi
      continue
    elif [ "$q" = '"' ]; then
      rest=${s:$i}
      span=${rest%%[\"\\\$\`]*}
      if [ -n "$span" ]; then
        cur+=$span
        i=$((i + ${#span}))
        [ $i -ge "$n" ] && break
      fi
    else
      rest=${s:$i}
      span=${rest%%$special*}
      if [ -n "$span" ]; then
        cur+=$span
        inword=1
        i=$((i + ${#span}))
        continue
      fi
    fi
    c=${s:$i:1}
    if [ "$q" = '"' ]; then
      case "$c" in
        '"') q='' ;;
        '\')
          i=$((i + 1))
          # inside double quotes the backslash stays unless it escapes one of these
          case "${s:$i:1}" in
            $'\n') ;;
            '$' | '`' | '"' | '\') cur+=${s:$i:1} ;;
            *) cur+="\\${s:$i:1}" ;;
          esac
          ;;
        '$')
          nx=${s:$((i + 1)):1}
          if [ "$nx" = '(' ]; then
            analyze_dq_subst '('
            cur+=${s:$i:$((SUBST_END - i + 1))}
            i=$SUBST_END
          else
            cur+=$c
          fi
          ;;
        '`')
          analyze_dq_subst '`'
          cur+=${s:$i:$((SUBST_END - i + 1))}
          i=$SUBST_END
          ;;
        *) cur+=$c ;;
      esac
    else
      case "$c" in
        "'" | '"')
          q=$c
          # $'...' and $"...": the $ is not part of the text, unless it is escaped or belongs to $$
          if [[ $cur == *'$' ]] && [[ ${s:0:$i} =~ (^|[^\\$])(\\*)(\$+)$ ]] \
            && [ $(((${#BASH_REMATCH[3]} - ${#BASH_REMATCH[2]} % 2) % 2)) -eq 1 ]; then
            cur=${cur%\$}
            [ "$c" = "'" ] && q=A
          fi
          inword=1
          ;;
        '\')
          i=$((i + 1))
          if [ "${s:$i:1}" != $'\n' ]; then cur+="${s:$i:1}"; inword=1; fi
          ;;
        ' ' | $'\t') flush_word ;;
        $'\n')
          # an empty line, or one that ends in | or &&, does not end the command
          if [ $inword -eq 1 ] || [ ${#words[@]} -gt 0 ]; then end_segment ';'; fi
          [ ${#delims[@]} -gt 0 ] && skip_heredocs
          ;;
        ';')
          end_segment ';'
          # ";;" (or ";&"): the next pattern of the case follows
          case "${s:$((i + 1)):1}" in ';' | '&') [ $cases -gt 0 ] && patt=1 ;; esac
          ;;
        '|')
          nx=${s:$((i + 1)):1}
          if [ "$nx" = '|' ]; then i=$((i + 1)); end_segment '||'
          elif [ "$nx" = '&' ]; then i=$((i + 1)); end_segment '|'
          else end_segment '|'; fi
          ;;
        '&')
          nx=${s:$((i + 1)):1}
          if [ "$nx" = '>' ] || { [ $inword -eq 1 ] && [[ $cur == *'>' || $cur == *'<' ]]; }; then
            cur+=$c; inword=1
          elif [ "$nx" = '&' ]; then i=$((i + 1)); end_segment '&&'
          else end_segment '&'; fi
          ;;
        '(')
          iw=$inword
          saved=''
          if [ $iw -eq 1 ] && [[ $cur == *'$' ]]; then
            cut_segment
          elif [ $iw -eq 1 ] || [ ${#words[@]} -gt 0 ]; then
            end_segment ';' # nothing to end in `echo x | (psql)`: the pipe goes on into the subshell
          fi
          # "case x in (x)": the optional "(" before a pattern opens nothing
          if [ $patt -eq 0 ] || [ $iw -eq 1 ]; then
            dirs+=("$GUARD_CWD")
            states+=("$cases $patt")
            o_words+=("$saved")
            cases=0
            patt=0
          fi
          ;;
        ')')
          end_segment ';'
          [ "$prev_dl" -eq 1 ] && prev_cmd=curl # `(echo $(curl ...)) | sh`
          if [ $patt -eq 1 ]; then
            patt=0
          elif [ ${#dirs[@]} -gt 0 ]; then
            GUARD_CWD=${dirs[${#dirs[@]} - 1]}
            read -r cases patt <<<"${states[${#states[@]} - 1]}"
            saved=${o_words[${#o_words[@]} - 1]}
            unset "dirs[${#dirs[@]} - 1]" "states[${#states[@]} - 1]" "o_words[${#o_words[@]} - 1]"
            [ -n "$saved" ] && resume_segment "$saved"
          fi
          ;;
        '`')
          end_segment ';'
          [ "$prev_dl" -eq 1 ] && prev_cmd=curl
          ;;
        '#')
          if [ $inword -eq 0 ]; then
            # comment: skip to the end of the line (i stops on the last comment character)
            rest=${s:$i}
            span=${rest%%$'\n'*}
            i=$((i + ${#span} - 1))
          else
            cur+=$c
          fi
          ;;
        '<')
          nx=${s:$((i + 1)):1}
          if [ "$nx" = '<' ] && [ "${s:$((i + 2)):1}" = '<' ]; then
            # herestring: keep a marker word so a shell receiving it can be checked
            flush_word
            words+=('<<<')
            i=$((i + 2))
          elif [ "$nx" = '<' ]; then
            # heredoc: read the delimiter word, remember it, skip the body at the next newline
            local j=$((i + 2)) d=''
            dq=0
            [ "${s:$j:1}" = '-' ] && j=$((j + 1))
            while [ "${s:$j:1}" = ' ' ] || [ "${s:$j:1}" = $'\t' ]; do j=$((j + 1)); done
            while [ $j -lt "$n" ]; do
              case "${s:$j:1}" in
                ' ' | $'\t' | $'\n' | ';' | '|' | '&' | '(' | ')' | '<' | '>') break ;;
                "'" | '"' | '\') dq=1 ;;
                *) d+=${s:$j:1} ;;
              esac
              j=$((j + 1))
            done
            delims+=("$d")
            delim_raw+=("$dq")
            delim_pipe+=("$pipe_id")
            flush_word
            i=$((j - 1))
          else
            cur+=$c; inword=1
          fi
          ;;
        *) cur+=$c; inword=1 ;;
      esac
    fi
    i=$((i + 1))
  done
  end_segment ';'
  # A "$(" whose ")" was not found (a case pattern or comment can hide it): check the cut commands too.
  while [ ${#o_words[@]} -gt 0 ]; do
    saved=${o_words[${#o_words[@]} - 1]}
    GUARD_CWD=${dirs[${#dirs[@]} - 1]} # a `cd` inside ends with it
    unset "o_words[${#o_words[@]} - 1]" "dirs[${#dirs[@]} - 1]"
    [ -n "$saved" ] || continue
    resume_segment "$saved"
    end_segment ';'
  done
}

analyze "$cmd" 0
# gate records live in .git/ultron; hand-editing them would forge a gate or an approval.
# In a linked worktree or submodule they live deeper, such as .git/worktrees/<name>/ultron.
lc=$(printf '%s' "$cmd" | tr '[:upper:]' '[:lower:]') # macOS file systems usually ignore case
if [[ $lc =~ \.git/([^[:space:]]*/)?ultron([^a-z0-9._-]|$) || $lc =~ ultron/(trusted|gates/|plans/) ]]; then
  ask "touching .git/ultron (gate and approval records)"
fi
if [ -n "$ASK_REASON" ]; then
  [ -n "$GATE_DIR" ] && ASK_REASON="$ASK_REASON.$(gate_note)"
  jq -nc --arg r "ultron guard: $ASK_REASON needs your approval (standards: outward-facing and destructive actions need it)." \
    '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"ask",permissionDecisionReason:$r}}'
fi
exit 0
