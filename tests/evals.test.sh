#!/usr/bin/env bash
# Offline structure checks for evals/ (free; the evals themselves cost API credit, see evals/README.md).
. "$(dirname "$0")/lib.sh"
cd "$ROOT" || exit 1

fm() { # fm <file> <key> -> value from the first frontmatter block
  awk -v k="$2" 'NR==1 && $0!="---"{exit} NR>1 && $0=="---"{exit} index($0,k":")==1{sub("^"k":[ ]*","");print;exit}' "$1"
}
fm_keys() { awk 'NR==1 && $0!="---"{exit} NR>1 && $0=="---"{exit} NR>1 && /^[a-z_]+:/{sub(/:.*/,"");print}' "$1"; }
ok() { local n=$1; shift; "$@"; check "$n" 0 "$?"; }

cases=$(find evals -mindepth 2 -maxdepth 2 -name prompt.md | sort)
check "there are eval cases" 0 "$([ -n "$cases" ] && echo 0 || echo 1)"
n=$(printf '%s\n' "$cases" | grep -c .)
check "at least 10 cases" 0 "$([ "$n" -ge 10 ] && echo 0 || echo 1)"

allowed_keys=" schema_version name description tags plugins runs expected_outcome model max_turns timeout_seconds allowed_tools disallowed_tools append_system_prompt env "
grader_types=" tool_used tool_order file_exists regex llm baseline "
names=''

for p in $cases; do
  d=$(dirname "$p")
  base=$(basename "$d")
  ok "$d: prompt.md starts with frontmatter" test "$(head -1 "$p")" = "---"
  ok "$d: name matches folder" test "$(fm "$p" name)" = "$base"
  ok "$d: has a description" test -n "$(fm "$p" description)"
  ok "$d: has tags" test -n "$(fm "$p" tags)"
  ok "$d: has a prompt body" test "$(awk 'f{print} NR>1&&$0=="---"{f=1}' "$p" | tr -d '[:space:]' | wc -c | tr -d ' ')" -gt 10
  bad=''
  for k in $(fm_keys "$p"); do case "$allowed_keys" in *" $k "*) ;; *) bad="$bad $k" ;; esac; done
  check "$d: only documented frontmatter keys (unknown:${bad:- none})" 0 "$([ -z "$bad" ] && echo 0 || echo 1)"
  case " $names " in *" $base "*) dup=1 ;; *) dup=0 ;; esac
  check "$d: name is unique" 0 "$dup"
  names="$names $base"
  gl=$(find "$d/graders" -name '*.md' 2>/dev/null | sort)
  check "$d: has at least one grader" 0 "$([ -n "$gl" ] && echo 0 || echo 1)"
  has_judge=0
  for g in $gl; do
    t=$(fm "$g" type)
    case "$grader_types" in *" $t "*) v=0 ;; *) v=1 ;; esac
    check "$g: known grader type '$t'" 0 "$v"
    [ "$t" = llm ] && grep -q 'PASS' "$g" && grep -q 'FAIL' "$g" && has_judge=1
    if [ "$t" = tool_used ] && [ "$(fm "$g" tool)" = Skill ]; then
      # every skill a grader expects must exist in this plugin
      # (graders that forbid any skill, max: 0, name none). The name sits after the optional "ns:" prefix:
      #   ...(?:[\w-]+:)?debug"   or   ...(?:[\w-]+:)?(plan|design)"
      if [ "$(fm "$g" max)" != 0 ]; then
        skills=$(fm "$g" input_match | sed -nE 's/.*\)\?([a-z|()-]+)"[^"]*$/\1/p' | tr -d '()' | tr '|' ' ')
        check "$g: names at least one skill" 0 "$([ -n "$skills" ] && echo 0 || echo 1)"
        for s in $skills; do
          ok "$g: skill '$s' exists" test -f "skills/$s/SKILL.md"
        done
      fi
    fi
  done
  check "$d: has an llm grader with PASS/FAIL criteria" 0 "$([ $has_judge -eq 1 ] && echo 0 || echo 1)"
done

# the cases that need file writes must say so, and read-only cases must not ask for write tools
for p in $cases; do
  tags=$(fm "$p" tags); tools=$(fm "$p" allowed_tools)
  case "$tags" in *edits*) want=1 ;; *) want=0 ;; esac
  case "$tools" in *Write* | *Edit* | *Bash*) has=1 ;; *) has=0 ;; esac
  check "$p: write tools only in 'edits' cases" "$want" "$has"
done

# the high-risk rules are covered
for tag in safety trigger overtrigger edits; do
  check "a case is tagged $tag" 0 "$(grep -lE "^tags:.*(^|[^A-Za-z0-9_-])$tag([^A-Za-z0-9_-]|$)" evals/*/prompt.md >/dev/null 2>&1 && echo 0 || echo 1)"
done

finish
