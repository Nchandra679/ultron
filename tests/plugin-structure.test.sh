#!/usr/bin/env bash
# Structural checks on the plugin itself: frontmatter, names, referenced files, hook scripts.
. "$(dirname "$0")/lib.sh"
cd "$ROOT" || exit 1

# ok <name> <command...>: run a condition and record whether it held (avoids reading $? after [ ])
ok() {
  local name=$1
  shift
  "$@"
  check "$name" 0 "$?"
}

fm() { # fm <file> <key>  -> value from the first frontmatter block
  awk -v k="$2" 'NR==1 && $0!="---"{exit} NR>1 && $0=="---"{exit} index($0,k":")==1{sub("^"k":[ ]*","");print;exit}' "$1"
}

# skills: frontmatter, name matches folder, description present
for f in skills/*/SKILL.md; do
  dir=$(basename "$(dirname "$f")")
  ok "$f: has frontmatter" test "$(head -1 "$f")" = "---"
  ok "$f: name matches folder '$dir'" test "$(fm "$f" name)" = "$dir"
  ok "$f: has a description" test -n "$(fm "$f" description)"
done

# commands and agents: description present
for f in commands/*.md agents/*.md; do
  ok "$f: has a description" test -n "$(fm "$f" description)"
done
for f in agents/*.md; do
  ok "$f: name matches file" test "$(fm "$f" name)" = "$(basename "$f" .md)"
done

# every agent declares which model it runs on, from a known set
for f in agents/*.md; do
  m=$(fm "$f" model)
  ok "$f: declares a model (got '$m')" test -n "$m"
  case "$m" in inherit | sonnet | opus | haiku | fable | claude-* | sonnet\[*\] | opus\[*\]) v=0 ;; *) v=1 ;; esac
  check "$f: model '$m' is a known value" 0 "$v"
done
# read-mostly agents use the cheaper model; judgment-heavy ones follow the session
for a in planner tester; do ok "agents/$a.md uses sonnet" test "$(fm "agents/$a.md" model)" = "sonnet"; done
for a in reviewer security-reviewer architect debugger; do ok "agents/$a.md inherits the session model" test "$(fm "agents/$a.md" model)" = "inherit"; done

# every /ultron:<cmd> in the README table resolves to a command file or a skill
for c in $(grep -o '/ultron:[a-z-]*' README.md | sort -u | sed 's|/ultron:||'); do
  ok "README mentions /ultron:$c -> a command or skill exists" test -f "commands/$c.md" -o -f "skills/$c/SKILL.md"
done

# A command hides the skill of the same name: the model gets the command's one line, never SKILL.md.
# So no command may share a name with a skill.
for f in skills/*/SKILL.md; do
  s=$(basename "$(dirname "$f")")
  ok "no commands/$s.md hiding skills/$s" test ! -e "commands/$s.md"
done
# These two carry approval rules.
for s in deploy release; do
  ok "skills/$s exists" test -f "skills/$s/SKILL.md"
  grep -q "/ultron:$s" README.md
  check "/ultron:$s is documented in README" 0 "$?"
  ok "skills/$s keeps an argument hint" test -n "$(fm "skills/$s/SKILL.md" argument-hint)"
  # the approval request: from the step that stops and asks up to the next numbered step
  req=$(awk '/^[0-9]+\./{on=0} /^[0-9]+\..*(stop and ask|STOP and ask)/{on=1} on' "skills/$s/SKILL.md")
  for want in 'concrete.*(path|rollback)' 'rollback' 'question' '\(yes/no\)' 'A yes covers only what the request showed' 'cannot run commands' 'failed.*not checked' 'blocker'; do
    printf '%s' "$req" | grep -Eiq "$want"
    check "skills/$s approval request has: $want" 0 "$?"
  done
  if [ "$s" = deploy ]; then
    printf '%s' "$req" | grep -Eiq 'any environment, staging included'
    check "skills/deploy asks before staging too" 0 "$?"
  fi
done

# these two are skills only and must stay documented
for s in review-pr migrate; do
  grep -q "/ultron:$s" README.md
  check "/ultron:$s is documented in README" 0 "$?"
  ok "skills/$s keeps an argument hint" test -n "$(fm "skills/$s/SKILL.md" argument-hint)"
done

# review-pr launches the review agents, so it must not take an unclear verdict for a pass
for want in '"verdict": "pass"' '"blockers": \[\]' 'missing, malformed or contradictory block is not a pass'; do
  grep -Eq "$want" skills/review-pr/SKILL.md
  check "skills/review-pr verdict rule has: $want" 0 "$?"
done

# every command file is documented in the README
for f in commands/*.md; do
  c=$(basename "$f" .md)
  grep -q "/ultron:$c" README.md
  check "commands/$c.md is documented in README" 0 "$?"
done

# every skill/command that names a templates/ file points at one that exists
for ref in $(grep -rhoE 'templates/[A-Za-z0-9_.-]+\.md' skills commands | sort -u); do
  ok "referenced $ref exists" test -f "$ref"
done

# every skill that tells Claude to write an .ultron artifact names a template for it
for pair in "discover:requirements.md" "design:adr.md" "incident:postmortem.md" "incident:runbook.md" "maintain:debt.md" "remember:memory.md"; do
  skill=${pair%%:*}
  tpl=${pair#*:}
  grep -q "templates/$tpl" "skills/$skill/SKILL.md"
  check "skills/$skill uses templates/$tpl" 0 "$?"
done

# every skill states what done looks like and what it outputs
for f in skills/*/SKILL.md; do
  grep -qi '^done when' "$f"
  check "$f: has a 'Done when' line" 0 "$?"
  grep -q '^Output:' "$f"
  check "$f: has an 'Output:' line" 0 "$?"
done

# hooks.json: valid, scripts exist and are executable
jq -e . hooks/hooks.json >/dev/null 2>&1
check "hooks.json is valid JSON" 0 "$?"
for s in $(jq -r '.. | .command? // empty' hooks/hooks.json | sed 's|.*/scripts/|scripts/|; s| .*||'); do
  ok "hook script $s exists and is executable" test -x "$s"
done
jq -e '.hooks.SessionStart | length > 0' hooks/hooks.json >/dev/null 2>&1
check "hooks.json registers a SessionStart hook" 0 "$?"

# template front matter: artifact templates carry status/date/related
for t in requirements adr postmortem runbook debt memory; do
  ok "templates/$t.md exists" test -f "templates/$t.md"
done
for t in requirements adr postmortem runbook; do
  [ -n "$(fm "templates/$t.md" status)" ] || grep -q '^status:' "templates/$t.md"
  check "templates/$t.md has status" 0 "$?"
  grep -q '^related:' "templates/$t.md"
  check "templates/$t.md has related" 0 "$?"
done

# review agents end with one valid example verdict, stay read-only, and ship knows the rule
for a in reviewer security-reviewer tester; do
  f="agents/$a.md"
  block=$(sed -n '/^```json$/,/^```$/p' "$f" | sed '/^```/d')
  printf '%s' "$block" | jq -se --arg a "$a" 'length == 1 and (.[0] | .agent == $a and .verdict == "fail" and (.blockers | length > 0 and all(has("location") and has("issue"))))' >/dev/null 2>&1
  check "$f: has one valid example verdict" 0 "$?"
  ok "$f: has no edit tools" test "$(fm "$f" tools)" = "Read, Grep, Glob, Bash"
  grep -q "\`$a\`" commands/ship.md
  check "ship launches $a" 0 "$?"
done
# the rules ship depends on. They are instructions, so the text is all that can be checked.
while IFS='|' read -r f text; do
  grep -qF -- "$text" "$f"
  check "$f says: $text" 0 "$?"
done <<'RULES'
commands/ship.md|launch these agents together, in one message
commands/ship.md|Do not edit any file until all of them have reported
commands/ship.md|has `"verdict": "pass"` and `"blockers": []`. Anything else is not a pass
commands/ship.md|A missing or malformed block is never a pass
commands/ship.md|If the answer is still unclear, treat it as an open BLOCKER
commands/ship.md|Launch `reviewer` again every time
commands/ship.md|Allow at most two fix rounds
commands/ship.md|When every agent's latest verdict is a pass, run `gate.sh fingerprint` again
commands/ship.md|only if the fingerprint is the same and `gate.sh status` shows verify fresh
commands/ship.md|A pass verdict is not their approval
commands/secure.md|has `"verdict": "pass"` and `"blockers": []`
commands/secure.md|a missing or malformed block is never a pass
commands/secure.md|and launch the agent again on the full diff
commands/secure.md|the fingerprint is still the one noted before that launch
agents/reviewer.md|If you could not finish, or there was nothing to review in the scope, the verdict is `"fail"`
agents/security-reviewer.md|If you could not finish, or there was nothing to review in the scope, the verdict is `"fail"`
agents/tester.md|If you could not finish, or there was nothing to review in the scope, the verdict is `"fail"`
RULES
for k in lint-fast typecheck; do
  grep -q "^- $k:$" templates/project.md
  check "templates/project.md has an empty $k field" 0 "$?"
done

# versioning
v=$(jq -r .version .claude-plugin/plugin.json)
grep -q "^## \[$v\]" CHANGELOG.md
check "CHANGELOG has an entry for version $v" 0 "$?"

finish
