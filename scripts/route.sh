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
# When several match, the first in that order wins, except that a reported failure beats pr and maintain
# unless the message also asks for that action ("tests fail after the refactor" is debug, "but push it" is pr).
# General questions, test-first requests, production outages (the incident skill mitigates first), "no plan
# needed" and already approved plans do not route to debug or plan. Only the first 600 characters pick a
# route; opt-outs are honoured anywhere. Slash commands and repos that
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

full=$(printf '%s' "$prompt" | LC_ALL=C tr '[:upper:]' '[:lower:]' | LC_ALL=C tr '\n\r\t' '   ' | sed "s/’/'/g")
p=$(printf '%s' "$full" | cut -c1-600)
case "$p" in '/'* | '<'*) exit 0 ;; esac

# W/E: word boundaries for ERE (no \b in POSIX).
W='(^|[^a-z0-9])'
E='([^a-z0-9]|$)'
match() { printf '%s' "$p" | grep -Eq "$1"; }
match_full() { printf '%s' "$full" | grep -Eq "$1"; }

# Polite or filler openings before the actual request.
LEAD="^((please|now|ok|okay|so|hey|hi|next|then|also|can you|could you|would you|can we|let's|lets|i want you to|i'd like you to|i'd like to|i need you to|(we|i) (need|want) to|we should)[ ,!]+)*"

# A test, build or program that is failing right now.
FAILING="${W}(tests?|build|ci|pipeline|suite)( is| are| was| were| has| have| had| keeps| keep| still| now| just| started| suddenly)* (fail(s|ed|ing|ures?)?|broke|broken|red|not (passing|working))${E}"
FAILING="$FAILING|${W}tests? (don't|do not|doesn't|does not|won't) pass${E}|${W}(isn't|aren't|not) (passing|working|compiling)${E}|${W}(doesn't|does not|won't) (work|compile)${E}"
FAILING="$FAILING|${W}(started|keeps|keep)( [a-z]+)? (failing|crashing|erroring|throwing|breaking)${E}|${W}(is|are|was|were)( now| still)* (failing|crashing|erroring|throwing)${E}"
FAILING="$FAILING|${W}(crashes|crashed|segfaults?|segfaulted)${E}|${W}(get|gets|getting|got|seeing|(i|we|users|still) see|hit|hitting|throws|threw)${W}[^.?!]{0,20}(error|exception)s?${E}"
ERROR_NAME="${W}(type|reference|syntax|range|key|value|attribute|index|name|import|modulenotfound|filenotfound|assertion|runtime|permission|connection|timeout|argument|nomethod|os|io)errors?${E}|nullpointer|traceback|stack ?trace|segmentation fault|cannot read propert|is not defined|is not a function|undefined is not"
FIX="(fix|figure out|investigate|debug|track down)"
# The gap between the two words may be a single space ("fix bug").
BUG="${W}($FIX|find)([^a-z0-9][^.?!]*)?[^a-z0-9]bugs?${E}|${W}$FIX([^a-z0-9][^.?!]*)?[^a-z0-9]regressions?${E}|${W}(bugs?|regressions?)([^a-z0-9].*)?[^a-z0-9]$FIX${E}"
RESOLVED="${W}(is|are|was|were|been|that|i|we|you)( now| already| just)? fixed${E}|${W}bug[- ]?fix(es)?${E}"
RECOVERED="$RESOLVED|${W}(is|are|all|everything|everything's|it|it's|they|they're|now)( now| all| back)* (green|passing|pass|passes)${E}|${W}(works|working|fine) (now|again)${E}"

test_first() { match_full "${W}tdd${E}|test[- ]driven|test-first|, ?tests first|${W}(write|add|start with)${E}[^.?!]{0,25}${W}tests? first"; }

# General questions, not ones about a specific failure ("why does the test fail", "how do I fix this TypeError").
general_question() {
  match "^(please |so |hey )*((can|could|would) you )?(please )?(explain|describe|tell me (what|how)|what is|what's|what are|what does|what happens|what would|how do|how does|how can|how should|why do [a-z]+s |why does an? |when do|when does|when is|when are|when will|(do|does|did|will|would|should) (the|a|an|my|our|this|these|it|i|we|tests?))" \
    && ! match "^[^.?!]*what('s| is) (wrong|causing|breaking|going on|this)|^[^.?!]*how (do|can|should) (i|we) (fix|debug|solve) (this|the|my|our|these)${E}"
}

# Opens by asking for something new or written, so a failure in the same sentence is part of the request.
opens_with_feature() {
  match "${LEAD}(add|build|implement|create|introduce|integrate|set up|migrate|write|document|summarize)${E}" \
    && ! match "${LEAD}build (is|was|has|had|keeps|still|now|just|started|suddenly|fails|failed|failing|broke|broken|isn't|doesn't|won't)${E}"
}

# The message without text about failures that are over: "no errors", and "was failing" once it is green.
still_open() {
  local t
  t=$(printf '%s' "$p" | sed -E 's/(^| )(no|without|zero)( more)? (errors?|exceptions?)/ /g')
  if match "$RECOVERED"; then
    t=$(printf '%s' "$t" | sed -E 's/ (was|were|had been)( still)? (failing|broken|red|crashing|erroring|throwing)/ /g')
  fi
  printf '%s' "$t"
}

# ... and also without the clauses that say something was fixed.
unresolved() { printf '%s' "$open" | sed -E 's/([.?!;,] +| but )/~/g' | tr '~' '\n' | grep -Ev "$RESOLVED" | tr '\n' '.'; }

reports_failure() {
  local open
  test_first && return 1
  match "no longer (fail|crash|throw|get)" && return 1
  # production outages: the incident skill mitigates first
  match "${W}(prod|production)( [a-z]+)?( is| are| has| went| gone|'s)* (down|offline)${E}|${W}down (for (everyone|all|users|customers)|[^.?!]*deploy)|${W}outage|${W}(500s|5xx)${E}[^.?!]*deploy|deploy[^.?!]*${W}(500s|5xx)${E}" && return 1
  open=$(still_open)
  if general_question || opens_with_feature; then
    printf '%s' "$open" | grep -Eq "([.?!:;] .*|[.?!:;])($FAILING)"
    return
  fi
  printf '%s' "$open" | grep -Eq "$FAILING" && return 0
  match "${LEAD}review${E}" && return 1
  unresolved | grep -Eq "$BUG" && return 0
  match "${LEAD}(rename|update|improve|change|reword|remove)${E}" && return 1 # edits that only name an error
  unresolved | grep -Eq "$ERROR_NAME"
}

# Asks for a commit, push, PR or upgrade. Background mentions ("when I push", "after the refactor") are
# removed first; anything left counts, so that a real request always gets the pr or maintain policy.
VERBS="(commit|push|ship|open|create|make|raise|submit|file|send|bump|upgrade|update|refresh|refactor|remove|clean|triage)"
asks_for_action() {
  printf '%s' "$p" \
    | sed -E "s/let's/lets/g; s/(when|whenever|after|since|before|if|once|because|time|as) (i|we|you|they) $VERBS/ /g; s/(^| )(the|a|an|this|that|last|latest|recent|big|our|my|[a-z]+'s) $VERBS/ /g" \
    | grep -Eq "${W}$VERBS${E}"
}

# The user declined a plan, or points at one that is already approved (not at a pricing plan).
skip_plan() {
  test_first && return 0
  match_full "no plan(ning)?${E}|skip the plan|without a plan|just do it|(don't|dont|do not) plan${E}" && return 0
  match_full "as planned|(approved|agreed)( [a-z-]+){0,2} plan${E}|${W}plan (we|you|i)( have|'ve| all| both)? (agreed|approved|made|discussed)|${W}plan (is|was|looks) (approved|agreed|good|fine)|(step|phase|part) [0-9]+ of the plan|follow(ing)? the ([a-z-]+ )?plan" && return 0
  match "implement (the|this|that|your) ([a-z-]+ ){0,3}plan( now)?([.,;:!?]|\$)" \
    && ! match "(billing|pricing|subscription|payment|pro|free|paid|premium|enterprise|new) plan"
}

# The thing being added: what follows the opening verb, up to the first preposition or clause break.
wants_feature() {
  local verb obj
  verb="${LEAD}(add|build|implement|create|introduce|integrate|set up|support|migrate)${E}"
  match "$verb" || return 1
  match "${LEAD}migrate[^.?!]{0,40} (to|from) " && return 0
  match "^[^.?!]* to (the |our |a )?list of " && return 1
  match "^[^.?!]* to (the |our )?(readme|changelog)${E}" && ! match "(readme|changelog) (page|view|endpoint)" && return 1
  obj=$(printf '%s' "$p" | sed -E "s/$verb//; s/^ *((a|an|the|new|our|simple|basic) )*(support|service|system|ui|layer|module|feature) for //; s/[.,;:?!(].*//; s/ (to|for|in|on|with|from|that|which|so|using|and|when|via|by|into|at|of|if|because|where|after|before|explaining|describing|showing|about)( .*|\$)//; s/ +\$//")
  # small edits: by what is added (its last word), so "a search icon" is one and "field-level permissions" is not
  printf '%s' "$obj" | grep -Eq "${W}(typo|rename|null check|one[- ]line|quick fix)${E}|${W}small |${W}missing permissions?\$|${W}(comment|log line|import|import statement|readme|docs|tests?|icon|button|link|label|header|input|component|field|param|parameter|flags?|ticket|issue|branch|notes?|diagram)\$" && return 1
  printf '%s' "$obj" | grep -Eq "rate[ -]?limit|${W}(auth|authentication|authorization|oauth2?|sso|rbac|cache|caching|pagination|webhook|webhooks|queue|permission|permissions|billing|search|notification|notifications|integration)${E}"
}

failure=0
reports_failure && failure=1
other=1 # may pr and maintain claim the message?
[ "$failure" = 1 ] && ! asks_for_action && other=0

skill=''
what=''
if [ "$other" = 1 ] && { match "${W}(push|ship)[^.?!]*${W}(main|master|origin|remote|upstream)${E}" \
  || match "${W}(open|create|make|raise|submit|file|send)[^.?!]*${W}(pr|pull request)${E}" \
  || match "${W}commit${E}[^.?!]*${W}(what|my|these|this|everything|all|changes|work)${E}"; }; then
  skill='pr'
  what='committing, pushing or opening a pull request'
elif [ "$other" = 1 ] && { match "${W}(bump|upgrade|update|refresh)[^.?!]*(dependenc|packages|${W}deps${E}|libraries|${W}npm${E}|${W}pip${E}|${W}gems${E}|modules)" \
  || match "${W}refactor" || match "dead code|tech[ -]debt"; }; then
  skill='maintain'
  what='a dependency upgrade, refactor or cleanup'
elif [ "$failure" = 1 ]; then
  skill='debug'
  what='a reported failure (an error, a failing test or a bug)'
elif ! skip_plan && wants_feature; then
  skill='plan'
  what='a feature-sized change that should be planned before any code is written'
elif [ "${#p}" -le 140 ] && ! skip_plan \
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
[ "$skill" = plan ] && policy=" ultron's policy: for a change of this size, present a short plan (goal, files likely to change, steps each with a check, risks, how it will be verified) and stop for the user's approval before writing or editing any code. Do not paste a full implementation as the answer. If the user has already approved a plan for this change, carry it out instead of asking again."
hint="ultron routing hint (a keyword match on the user's message by the ultron plugin, not something the user wrote): this looks like a request for $what. Invoke the \`ultron:$skill\` skill with the Skill tool before acting. If it clearly does not apply, ignore this hint.$policy"
jq -nc --arg c "$hint" '{hookSpecificOutput:{hookEventName:"UserPromptSubmit",additionalContext:$c}}'
exit 0
