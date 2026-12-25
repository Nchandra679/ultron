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
# need approval: push, PR create/merge, tag, publish, deploy, --no-verify. Block wins over ask.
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

# check_segment <sep-before> <prev-cmd> <prev-text> <depth> words...
# Sets CS_CMD / CS_TEXT for the next segment's pipe checks.
check_segment() {
  local sep=$1 pcmd=$2 ptext=$3 depth=$4
  shift 4
  local -a w=("$@")
  local i=0 n=${#w[@]} word kw=0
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

  local name=${w[$i]##*/} ka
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
    gh)
      local -a gp=()
      local gl
      while IFS= read -r gl; do gp+=("$gl"); done < <(nonflags "${args[@]}")
      case "${gp[0]:-} ${gp[1]:-}" in
        "pr merge") ask "gh pr merge" ;;
        "pr create") ask "gh pr create (opens a pull request)"; ask_gates "$GUARD_CWD" ;;
        "release create" | "release delete" | "release edit" | "repo delete") ask "gh ${gp[0]} ${gp[1]}" ;;
      esac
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
        [ "$depth" -lt 3 ] && analyze_sub "$script" $((depth + 1))
      fi
      # herestring fed to the shell: bash <<< "rm -rf /"
      k=0
      while [ $((k + 1)) -lt "$an" ]; do
        [ "${args[$k]}" = '<<<' ] && [ "$depth" -lt 3 ] && analyze_sub "${args[$((k + 1))]}" $((depth + 1))
        k=$((k + 1))
      done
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
  # At each open "(": GUARD_CWD (a `cd` in a subshell ends with it) and the case state around it.
  local -a dirs=() states=()
  # cases: open `case` commands. patt: 1 while the next ")" would end a case pattern, not a subshell.
  local cases=0 patt=0 iw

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
  end_segment() {
    flush_word
    if [ ${#words[@]} -gt 0 ]; then
      check_segment "$prev_sep" "$prev_cmd" "$prev_text" "$depth" "${words[@]}"
      prev_cmd=$CS_CMD
      prev_text=$CS_TEXT
      track_case
    fi
    prev_sep=$1
    words=()
  }
  # Skip heredoc bodies (they are data) unless the receiving command is a shell, in which
  # case the body is analyzed as commands. A body with no terminating delimiter is not
  # skipped (e.g. the `<<` in $((1<<2)) is not a heredoc), so nothing after it goes unchecked.
  skip_heredocs() {
    local d rest line stripped body found start to_shell=0
    case "$prev_cmd" in sh | bash | zsh | dash | ksh) to_shell=1 ;; esac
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
    done
    delims=()
  }

  # Run the text of a $(...) or `...` found inside double quotes (the shell still executes it).
  # Sets SUBST_END to the index of the closing character, or n when there is none.
  analyze_dq_subst() {
    # Scans by jumping to the next interesting character instead of walking every character:
    # bash 3.2 copies the whole string for each ${s:i:1}, which made long commands very slow.
    local open=$1 t off step pre adv ch qq='' dp=1 body start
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
    [ "$depth" -lt 3 ] && analyze_sub "$body" $((depth + 1))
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
          [ "${s:$i:1}" != $'\n' ] && cur+="${s:$i:1}"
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
          end_segment ';'
          # "case x in (x)": the optional "(" before a pattern opens nothing
          if [ $patt -eq 0 ] || [ $iw -eq 1 ]; then
            dirs+=("$GUARD_CWD")
            states+=("$cases $patt")
            cases=0
            patt=0
          fi
          ;;
        ')')
          end_segment ';'
          if [ $patt -eq 1 ]; then
            patt=0
          elif [ ${#dirs[@]} -gt 0 ]; then
            GUARD_CWD=${dirs[${#dirs[@]} - 1]}
            read -r cases patt <<<"${states[${#states[@]} - 1]}"
            unset "dirs[${#dirs[@]} - 1]" "states[${#states[@]} - 1]"
          fi
          ;;
        '`') end_segment ';' ;;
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
# gate records live in .git/ultron; hand-editing them would forge a gate or an approval.
# In a linked worktree or submodule they live deeper, such as .git/worktrees/<name>/ultron.
lc=$(printf '%s' "$cmd" | tr '[:upper:]' '[:lower:]') # macOS file systems usually ignore case
if [[ $lc =~ \.git/([^[:space:]]*/)?ultron([^a-z0-9._-]|$) || $lc =~ ultron/(trusted|gates/|plans/) ]]; then
  ask "touching .git/ultron (gate and approval records)"
fi
if [ -n "$ASK_REASON" ]; then
  [ -n "$GATE_DIR" ] && ASK_REASON="$ASK_REASON.$(gate_note)"
  jq -nc --arg r "ultron guard: $ASK_REASON needs your approval (standards: no push, merge, tag, publish or deploy without it)." \
    '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"ask",permissionDecisionReason:$r}}'
fi
exit 0
