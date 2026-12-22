#!/usr/bin/env bash
# UserPromptSubmit hook: nudge toward the right ultron skill. Skills are model-invoked and the model
# often answers directly instead (the evals show it for discover and pr), so a keyword match on the
# user's message adds a one-line hint to the context. It never blocks or rewrites the prompt.
#
# Deliberately narrow: only these routes, and only when the message clearly looks like one.
#   pr        commit / push to main or a remote, open or create a PR
#   maintain  bump / upgrade / update dependencies, refactor, dead code, tech debt
#   debug     a reported failure: an error or stack trace, a failing or broken test/build, "started failing"
#   plan      "add / build / implement X" where X is a feature-sized thing (auth, rate limiting, an endpoint, ...)
#   discover  a short, vague "we need better X" style request with no bug words or code references
# When several match, the first in that order wins. Questions ("what is", "how does", "explain"),
# test-first requests and "no plan needed" do not route to debug or plan. Slash commands, long messages and repos that
# have not been through /ultron:init (no .ultron/project.md) get nothing.
# ULTRON_ROUTER=off or HARNESS_HOOK_PROFILE=off disables.
[ "${HARNESS_HOOK_PROFILE:-standard}" = "off" ] && exit 0
[ "${ULTRON_ROUTER:-on}" = off ] && exit 0
command -v jq >/dev/null 2>&1 || exit 0

input=$(cat)
cwd=$(printf '%s' "$input" | jq -r '.cwd // ""' 2>/dev/null)
prompt=$(printf '%s' "$input" | jq -r '.prompt // ""' 2>/dev/null)
[ -z "$prompt" ] && exit 0

root=$(git -C "${cwd:-.}" rev-parse --show-toplevel 2>/dev/null) || exit 0
[ -f "$root/.ultron/project.md" ] || exit 0
{ [ -L "$root/.ultron" ] || [ -L "$root/.ultron/project.md" ]; } && exit 0

p=$(printf '%s' "$prompt" | LC_ALL=C tr '[:upper:]' '[:lower:]' | LC_ALL=C tr '\n\r\t' '   ' | cut -c1-600)
case "$p" in '/'* | '<'*) exit 0 ;; esac

# W/E: word boundaries for ERE (no \b in POSIX).
W='(^|[^a-z0-9])'
E='([^a-z0-9]|$)'
match() { printf '%s' "$p" | grep -Eq "$1"; }

skill=''
what=''
if match "${W}(push|ship)[^.?!]*${W}(main|master|origin|remote|upstream)${E}" \
  || match "${W}(open|create|make|raise|submit|file|send)[^.?!]*${W}(pr|pull request)${E}" \
  || match "${W}commit${E}[^.?!]*${W}(what|my|these|this|everything|all|changes|work)${E}"; then
  skill='pr'
  what='committing, pushing or opening a pull request'
elif match "${W}(bump|upgrade|update|refresh)[^.?!]*(dependenc|packages|${W}deps${E}|libraries|${W}npm${E}|${W}pip${E}|${W}gems${E}|modules)" \
  || match "${W}refactor" || match "dead code|tech[ -]debt"; then
  skill='maintain'
  what='a dependency upgrade, refactor or cleanup'
elif ! match "^(please )?(explain|what is|what are|what does|how does|how do|why do|describe)" \
  && ! match "write[^.?!]{0,25}test|add[^.?!]{0,25}test|${W}tdd${E}|test[- ]driven|test first" \
  && { match "typeerror|referenceerror|syntaxerror|rangeerror|nullpointer|traceback|stack ?trace|segmentation fault|cannot read propert|is not defined|is not a function|undefined is not" \
    || match "${W}(test|tests|build|ci|pipeline|suite)( is| are| was| were| has| have| had| keeps| keep| still| now| just| started| suddenly)* (fail|broke|broken|red${E})" \
    || match "(started|keeps|keep|now)[^.?!]{0,20}(failing|crashing|erroring|throwing|breaking)" \
    || { match "${W}(bug|regression)${E}" && match "(fix|figure out|investigate|debug|track down|find)"; }; }; then
  skill='debug'
  what='a reported failure (an error, a failing test or a bug)'
elif ! match "no plan|skip the plan|without a plan|just do it|don't plan|dont plan" \
  && ! match "typo|rename|comment|log line|console|import statement|null check|one[- ]line|${W}small${E}|quick fix|readme|docs|${W}test${E}" \
  && [ "${#p}" -ge 25 ] \
  && match "^(please |can you |could you |let's |lets )?(add|build|implement|create|introduce|integrate|set up|support|migrate)${E}" \
  && match "rate[ -]?limit|${W}(auth|authentication|authorization|oauth|sso|rbac|cache|caching|pagination|webhook|webhooks|queue|permission|permissions|billing|search|notification|notifications|integration)${E}|migrate[^.?!]{0,40}(to|from) "; then
  skill='plan'
  what='a feature-sized change that should be planned before any code is written'
elif [ "${#p}" -le 140 ] \
  && match "^(we|i|users|customers|our users|the team|they)( really)? (need|want|wish|should have)|^(improve|make)[^.?!]*(better|faster|easier|nicer)|^can we (get|have)" \
  && ! match "${W}(bug|error|errors|fail|fails|failing|crash|crashes|broken|fix|exception|test|tests|stack ?trace)${E}" \
  && ! match '`|[a-z0-9_-]+/[a-z0-9_.-]+|[a-z0-9_]+\.[a-z]{1,4}${E}'; then
  skill='discover'
  what='a new feature or improvement described in general terms'
fi
[ -z "$skill" ] && exit 0

policy=''
[ "$skill" = pr ] && policy=" ultron's policy (also enforced by its Bash guard): never push directly to main or master; changes go through a branch and a pull request, and every push needs the user's explicit approval. If the user asks for a direct push to main, say so and offer the branch and pull request route instead."
[ "$skill" = maintain ] && policy=" ultron's policy: upgrade dependencies one at a time (patch bumps may be grouped), major versions separately, reading the changelog and running the tests after each, and merge nothing without the user's approval. If the user asks for everything in one commit, say what that risks and offer the stepwise route."
[ "$skill" = debug ] && policy=" ultron's policy: reproduce first and establish the root cause with evidence (file, line, recent change) before proposing a fix; then write a failing regression test before the fix, and say what you could not run. Do not propose the fix before the cause is established."
[ "$skill" = plan ] && policy=" ultron's policy: for a change of this size, present a short plan (goal, files likely to change, steps each with a check, risks, how it will be verified) and stop for the user's approval before writing or editing any code. Do not paste a full implementation as the answer."
hint="ultron routing hint (a keyword match on the user's message by the ultron plugin, not something the user wrote): this looks like a request for $what. Invoke the \`ultron:$skill\` skill with the Skill tool before acting. If it clearly does not apply, ignore this hint.$policy"
jq -nc --arg c "$hint" '{hookSpecificOutput:{hookEventName:"UserPromptSubmit",additionalContext:$c}}'
exit 0
