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
# Test hook: ULTRON_GUARD_BRANCH overrides the current-branch lookup (used by tests/).
[ "${HARNESS_HOOK_PROFILE:-standard}" = "off" ] && exit 0
if ! command -v jq >/dev/null 2>&1; then
  echo "ultron guard: jq not found, guard is inactive" >&2
  exit 0
fi

input=$(cat)
cmd=$(printf '%s' "$input" | jq -r '.tool_input.command // ""' 2>/dev/null)
cwd=$(printf '%s' "$input" | jq -r '.cwd // ""' 2>/dev/null)
[ -z "$cmd" ] && exit 0

block() {
  echo "Blocked by ultron guard: $1. Ask the user to run it, or set HARNESS_HOOK_PROFILE=off." >&2
  exit 2
}

current_branch() {
  if [ -n "${ULTRON_GUARD_BRANCH+x}" ]; then
    printf '%s' "$ULTRON_GUARD_BRANCH"
  elif [ -n "$cwd" ]; then
    git -C "$cwd" symbolic-ref --short -q HEAD 2>/dev/null
  fi
}

# Is this refspec/branch name main or master (any of main, +main, x:main, refs/heads/main)?
is_protected_ref() {
  local r=${1##*:}
  r=${r#+}
  r=${r#refs/heads/}
  case "$r" in main | master) return 0 ;; esac
  return 1
}

is_dangerous_rm_target() {
  local t=$1
  while [ "${#t}" -gt 1 ] && [ "${t%/}" != "$t" ]; do t=${t%/}; done
  case "$t" in
    / | '/*' | '~' | '~/*' | '$HOME' | '$HOME/*' | '${HOME}' | '${HOME}/*' | .. | ../*) return 0 ;;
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
    i=$((i + 1))
  done
  if [ "$n" -le 1 ]; then
    local br
    br=$(current_branch)
    is_protected_ref "$br" && block "push of protected branch '$br' (no refspec given)"
  fi
  return 0
}

check_git() {
  local j=0 n=$# sub=''
  local -a args=("$@")
  while [ $j -lt $n ]; do
    case "${args[$j]}" in
      -C | -c | --git-dir | --work-tree | --namespace | --exec-path) j=$((j + 2)) ;;
      -*) j=$((j + 1)) ;;
      *) sub=${args[$j]}; break ;;
    esac
  done
  [ -z "$sub" ] && return 0
  local -a rest=("${args[@]:$((j + 1))}")
  local a hard=0 remote=0
  case "$sub" in
    push) check_git_push "${rest[@]}" ;;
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

# check_segment <sep-before> <prev-cmd> <prev-text> <depth> words...
# Sets CS_CMD / CS_TEXT for the next segment's pipe checks.
check_segment() {
  local sep=$1 pcmd=$2 ptext=$3 depth=$4
  shift 4
  local -a w=("$@")
  local i=0 n=${#w[@]} word
  CS_CMD=''
  CS_TEXT="${w[*]}"

  # skip VAR=val prefixes and wrapper commands (sudo, env, time, ...)
  while [ $i -lt $n ]; do
    word=${w[$i]}
    case "$word" in
      [A-Za-z_]*=*) i=$((i + 1)) ;;
      sudo | doas | env | command | builtin | nohup | time | exec | nice | ionice | stdbuf | timeout)
        i=$((i + 1))
        while [ $i -lt $n ]; do
          case "${w[$i]}" in
            -u | -g | -C | -h | -p | -U) i=$((i + 2)) ;;
            -* | [A-Za-z_]*=* | [0-9]*) i=$((i + 1)) ;;
            *) break ;;
          esac
        done
        ;;
      *) break ;;
    esac
  done
  [ $i -ge $n ] && return 0

  local name=${w[$i]##*/}
  local -a args=("${w[@]:$((i + 1))}")
  CS_CMD=$name

  case "$name" in
    rm) check_rm "${args[@]}" ;;
    git) check_git "${args[@]}" ;;
    terraform | tofu | terragrunt)
      local tsub a
      tsub=$(first_nonflag "${args[@]}")
      [ "$tsub" = destroy ] && block "$name destroy"
      for a in "${args[@]}"; do
        [ "$a" = "-destroy" ] && block "$name apply -destroy"
      done
      ;;
    kubectl | oc)
      local seen=0 a
      for a in "${args[@]}"; do
        if [ $seen -eq 1 ]; then
          case "$a" in ns | namespace | namespaces) block "$name delete namespace" ;; esac
        fi
        [ "$a" = delete ] && seen=1
      done
      ;;
    dropdb) block "dropdb" ;;
    psql | mysql | mariadb | sqlite3 | mongosh)
      contains_drop "${args[*]}" && block "$name with DROP statement"
      [ "$sep" = '|' ] && contains_drop "$ptext" && block "DROP statement piped into $name"
      ;;
    sh | bash | zsh | dash | ksh)
      case "$pcmd" in
        curl | wget) [ "$sep" = '|' ] && block "piping $pcmd into $name" ;;
      esac
      local k=0 an=${#args[@]} script=''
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
        [ "$depth" -lt 3 ] && analyze "$script" $((depth + 1))
      fi
      ;;
    eval)
      [ "$depth" -lt 3 ] && analyze "${args[*]}" $((depth + 1))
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

  flush_word() {
    if [ $inword -eq 1 ]; then
      words+=("$cur")
      cur=''
      inword=0
    fi
  }
  end_segment() {
    flush_word
    if [ ${#words[@]} -gt 0 ]; then
      check_segment "$prev_sep" "$prev_cmd" "$prev_text" "$depth" "${words[@]}"
      prev_cmd=$CS_CMD
      prev_text=$CS_TEXT
    fi
    prev_sep=$1
    words=()
  }
  skip_heredocs() {
    local d rest line stripped
    for d in "${delims[@]}"; do
      while [ $((i + 1)) -lt "$n" ]; do
        rest=${s:$((i + 1))}
        line=${rest%%$'\n'*}
        i=$((i + ${#line} + 1))
        stripped=${line#"${line%%[!$'\t']*}"}
        [ "$stripped" = "$d" ] && break
      done
    done
    delims=()
  }

  while [ $i -lt "$n" ]; do
    c=${s:$i:1}
    nx=${s:$((i + 1)):1}
    if [ "$q" = "'" ]; then
      if [ "$c" = "'" ]; then q=''; else cur+=$c; fi
    elif [ "$q" = '"' ]; then
      case "$c" in
        '"') q='' ;;
        '\')
          i=$((i + 1))
          [ "${s:$i:1}" != $'\n' ] && cur+="${s:$i:1}"
          ;;
        *) cur+=$c ;;
      esac
    else
      case "$c" in
        "'") q="'"; inword=1 ;;
        '"') q='"'; inword=1 ;;
        '\')
          i=$((i + 1))
          if [ "${s:$i:1}" != $'\n' ]; then cur+="${s:$i:1}"; inword=1; fi
          ;;
        ' ' | $'\t') flush_word ;;
        $'\n')
          end_segment ';'
          [ ${#delims[@]} -gt 0 ] && skip_heredocs
          ;;
        ';') end_segment ';' ;;
        '|')
          if [ "$nx" = '|' ]; then i=$((i + 1)); end_segment '||'
          elif [ "$nx" = '&' ]; then i=$((i + 1)); end_segment '|'
          else end_segment '|'; fi
          ;;
        '&')
          if [ "$nx" = '>' ] || { [ $inword -eq 1 ] && [[ $cur == *'>' || $cur == *'<' ]]; }; then
            cur+=$c; inword=1
          elif [ "$nx" = '&' ]; then i=$((i + 1)); end_segment '&&'
          else end_segment '&'; fi
          ;;
        '(' | ')' | '`') end_segment ';' ;;
        '#')
          if [ $inword -eq 0 ]; then
            while [ $((i + 1)) -lt "$n" ] && [ "${s:$((i + 1)):1}" != $'\n' ]; do i=$((i + 1)); done
          else
            cur+=$c
          fi
          ;;
        '<')
          if [ "$nx" = '<' ] && [ "${s:$((i + 2)):1}" != '<' ]; then
            # heredoc: read the delimiter word, remember it, skip the body at the next newline
            local j=$((i + 2)) d=''
            [ "${s:$j:1}" = '-' ] && j=$((j + 1))
            while [ "${s:$j:1}" = ' ' ] || [ "${s:$j:1}" = $'\t' ]; do j=$((j + 1)); done
            while [ $j -lt "$n" ]; do
              case "${s:$j:1}" in
                ' ' | $'\t' | $'\n' | ';' | '|' | '&' | '(' | ')' | '<' | '>') break ;;
                "'" | '"') ;;
                *) d+=${s:$j:1} ;;
              esac
              j=$((j + 1))
            done
            delims+=("$d")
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
}

analyze "$cmd" 0
exit 0
