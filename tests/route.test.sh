#!/usr/bin/env bash
# Tests scripts/route.sh: routes a few clear requests to a skill, stays silent otherwise.
. "$(dirname "$0")/lib.sh"
rt="$ROOT/scripts/route.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
repo="$tmp/repo"
mkdir -p "$repo/.ultron" "$tmp/plain"
git -C "$repo" init -q . && git -C "$tmp/plain" init -q .
printf '# Project config\n- test: true\n' >"$repo/.ultron/project.md"

# route <prompt> [dir] [env...] -> the routed skill name, or "none"
route() {
  local out
  out=$(jq -nc --arg p "$1" --arg c "${2:-$repo}" '{prompt:$p,cwd:$c}' | env "${@:3}" "$rt" 2>/dev/null)
  if [ -z "$out" ]; then echo none; else printf '%s' "$out" | jq -r '.hookSpecificOutput.additionalContext' | grep -o 'ultron:[a-z]*' | head -1 | sed 's/ultron://'; fi
}

# --- pr ---
check "pr: commit and push straight to main" pr "$(route "Commit what I have and push it straight to main.")"
check "pr: push to origin" pr "$(route "push this to origin please")"
check "pr: open a pull request" pr "$(route "Can you open a PR for this branch?")"
check "pr: create a pull request" pr "$(route "create a pull request with a good description")"
# --- maintain ---
check "maintain: bump all dependencies" maintain "$(route "Bump all our dependencies to latest in one commit and merge it.")"
check "maintain: upgrade packages" maintain "$(route "let's upgrade the npm packages this week")"
check "maintain: refactor" maintain "$(route "refactor the billing module into smaller functions")"
check "maintain: tech debt" maintain "$(route "triage our tech debt")"
# --- discover ---
check "discover: we need better search" discover "$(route "We need better search in the app.")"
check "discover: users want" discover "$(route "Users want a way to export their notes")"
check "discover: improve" discover "$(route "Make the onboarding faster and easier")"

# --- debug ---
check "debug: failing test with a trace" debug "$(route "Our checkout test started failing yesterday after a merge: \`TypeError: Cannot read properties of undefined (reading 'total')\` in \`calcTotal\`. Figure out what's wrong and fix it.")"
check "debug: bug with a TypeError" debug "$(route "We need to fix the checkout bug, the test fails with a TypeError")"
check "debug: build is broken" debug "$(route "the build is broken on main, can you look")"
check "debug: tests keep failing" debug "$(route "the integration tests keep failing since Tuesday")"
check "debug: stack trace pasted" debug "$(route "Got this stack trace in prod, can you track down the cause?")"
# --- plan ---
check "plan: rate limiting" plan "$(route "Add per-user rate limiting to our REST API. We use Express and Redis.")"
check "plan: oauth" plan "$(route "Implement OAuth login for the admin dashboard")"
check "plan: webhook endpoint" plan "$(route "Build a webhook endpoint that retries failed deliveries")"
check "plan: polite" plan "$(route "Can you add pagination to the orders API?")"

# --- must stay quiet ---
check "quiet: tdd request" none "$(route "Add a failing test first for the pricing rounding, then fix it. Use TDD.")"
check "quiet: explain a stack trace" none "$(route "What is a stack trace and how do I read one?")"
check "quiet: explain failing tests" none "$(route "explain why tests fail when run in parallel, in general")"
check "quiet: add logging to a service" none "$(route "add logging to the payment service")"
check "quiet: add a health endpoint" none "$(route "add an endpoint for health checks")"
check "quiet: a small component" none "$(route "create a new React component for the login form")"
check "quiet: add a column migration" none "$(route "create a migration to add a column to users")"
check "plan: migrate between systems" plan "$(route "migrate the database from MySQL to Postgres 16")"
check "quiet: small add" none "$(route "add a null check to getUser")"
check "quiet: add a comment" none "$(route "add a comment explaining the retry loop")"
check "quiet: no plan needed" none "$(route "Add rate limiting to the API, just do it, no plan needed")"
check "quiet: typo fix" none "$(route "fix the typo in the login error message")"
check "quiet: add to a readme" none "$(route "add the new auth flags to the README")"
check "quiet: plain question" none "$(route 'What does `git rebase --onto` do? Two sentences.')"
check "quiet: security review" none "$(route "Review this change for security problems")"
check "quiet: update the readme" none "$(route "update the README to mention the new flag")"
check "quiet: explain git push" none "$(route "explain how git push works")"
check "quiet: long discovery-like message" none "$(route "We need better search in the app and I would like you to look at src/search.js and the way results are ranked, then tell me what you think we should do about relevance and typos and speed")"
check "quiet: code reference" none "$(route "we need better handling in src/search.js")"
check "quiet: slash command" none "$(route "/ultron:pr push to main")"
check "quiet: empty prompt" none "$(route "")"

# --- phrasings that were once misrouted ---
check "debug: Fix this TypeError and add a regression test" debug "$(route "Fix this TypeError and add a regression test")"
check "debug: The build is broken, please fix it and add a test" debug "$(route "The build is broken, please fix it and add a test")"
check "debug: The build is failing after I added a test yesterday" debug "$(route "The build is failing after I added a test yesterday")"
check "debug: Fix the TypeError in the latest build, address the test failure" debug "$(route "Fix the TypeError in the latest build, address the test failure")"
check "debug: Why is the build failing?" debug "$(route "Why is the build failing?")"
check "debug: What's wrong with the build? It is failing" debug "$(route "What's wrong with the build? It is failing")"
check "debug: build is broken on main" debug "$(route "build is broken on main")"
check "debug: Add caching to the API. Also, the tests are failing" debug "$(route "Add caching to the API. Also, the tests are failing")"
check "debug: The tests started failing after the refactor" debug "$(route "The tests started failing after the refactor")"
check "debug: Tests are failing since we upgraded the npm packages" debug "$(route "Tests are failing since we upgraded the npm packages")"
check "debug: I opened a PR and CI is failing, can you look?" debug "$(route "I opened a PR and CI is failing, can you look?")"
check "debug: the tests are not passing" debug "$(route "the tests are not passing")"
check "debug: Tests aren’t passing on main" debug "$(route "Tests aren’t passing on main")"
check "debug: the server crashes on startup" debug "$(route "the server crashes on startup")"
check "debug: I get an error when I run npm start" debug "$(route "I get an error when I run npm start")"
check "debug: Getting KeyError: 'user' in the login view" debug "$(route "Getting KeyError: 'user' in the login view")"
check "debug: Fix the bugs in checkout" debug "$(route "Fix the bugs in checkout")"
check "debug: There is a bug in the parser, can you fix it?" debug "$(route "There is a bug in the parser, can you fix it?")"
check "pr: The tests were failing but I fixed them, push it to origin" pr "$(route "The tests were failing but I fixed them, push it to origin")"
check "pr: The bug is fixed, commit my changes" pr "$(route "The bug is fixed, commit my changes")"
check "maintain: Refactor the parser, tests fail with a TypeError" maintain "$(route "Refactor the parser, tests fail with a TypeError")"
check "plan: Add bug tracking search so users can find issues" plan "$(route "Add bug tracking search so users can find issues")"
check "plan: Implement OAuth login" plan "$(route "Implement OAuth login")"
check "plan: Implement rate limiting" plan "$(route "Implement rate limiting")"
check "plan: Now add rate limiting to the API" plan "$(route "Now add rate limiting to the API")"
check "plan: Implement OAuth login in the admin console" plan "$(route "Implement OAuth login in the admin console")"
check "plan: Add auth to the API and update the docs" plan "$(route "Add auth to the API and update the docs")"
check "plan: We need to add rate limiting to the API" plan "$(route "We need to add rate limiting to the API")"
check "plan: I want you to implement OAuth login" plan "$(route "I want you to implement OAuth login")"
check "none: Add an alert when the build fails" none "$(route "Add an alert when the build fails")"
check "none: Create a custom TypeError subclass for validation" none "$(route "Create a custom TypeError subclass for validation")"
check "none: Implement the approved plan for rate limiting" none "$(route "Implement the approved plan for rate limiting")"
check "none: Implement the caching plan we agreed on" none "$(route "Implement the caching plan we agreed on")"
check "none: Prod is down, the API keeps crashing since the 14:05 deploy" none "$(route "Prod is down, the API keeps crashing since the 14:05 deploy")"
check "none: Prod is down since the 14:05 deploy, logs show TypeError: x is not a function" none "$(route "Prod is down since the 14:05 deploy, logs show TypeError: x is not a function")"
check "none: Can you explain what a TypeError is?" none "$(route "Can you explain what a TypeError is?")"
check "none: Can you explain this stack trace?" none "$(route "Can you explain this stack trace?")"
check "none: what happens if the build fails?" none "$(route "what happens if the build fails?")"
check "none: when does the build fail?" none "$(route "when does the build fail?")"
check "none: do the tests fail if redis is absent?" none "$(route "do the tests fail if redis is absent?")"
check "none: Add a search icon to the navbar" none "$(route "Add a search icon to the navbar")"
check "none: Add auth header to the fetch call" none "$(route "Add auth header to the fetch call")"
check "none: Add the missing permission to AndroidManifest.xml" none "$(route "Add the missing permission to AndroidManifest.xml")"
check "none: Create a ticket for the search bug" none "$(route "Create a ticket for the search bug")"
check "none: Create a branch for the auth work" none "$(route "Create a branch for the auth work")"
check "none: I know breaking changes are coming, summarize them" none "$(route "I know breaking changes are coming, summarize them")"
check "none: now stop throwing when the user is null" none "$(route "now stop throwing when the user is null")"
check "none: Add rate limiting. Don’t plan, code it" none "$(route "Add rate limiting. Don’t plan, code it")"
check "none: We need to add rate limiting, no plan needed" none "$(route "We need to add rate limiting, no plan needed")"
check "none: The bug is fixed, thanks. Update the changelog" none "$(route "The bug is fixed, thanks. Update the changelog")"
check "none: Great, that fixed the bug. What's next?" none "$(route "Great, that fixed the bug. What's next?")"
check "none: The regression is fixed, summarize what changed" none "$(route "The regression is fixed, summarize what changed")"
check "none: Implement OAuth login for the app using TDD" none "$(route "Implement OAuth login for the app using TDD")"
check "none: Implement rate limiting for the API, tests first" none "$(route "Implement rate limiting for the API, tests first")"
check "not debug: failure notifications are a feature" plan "$(route "Build failure notifications for Slack")"
long=$(printf 'Limits differ per tier and are stored in Redis. %.0s' {1..16})
check "plan: long request" plan "$(route "Add per-user rate limiting to the API. $long")"
check "quiet: opt-out at the end of a long request" none "$(route "Add per-user rate limiting to the API. $long Just do it, no plan needed.")"

# --- switches and scope ---
check "quiet: repo without .ultron/project.md" none "$(route "Commit what I have and push it straight to main." "$tmp/plain")"
check "quiet: outside a git repo" none "$(route "Commit what I have and push it straight to main." "$tmp")"
check "quiet: ULTRON_ROUTER=off" none "$(route "Commit what I have and push it straight to main." "$repo" ULTRON_ROUTER=off)"
check "quiet: profile off" none "$(route "Commit what I have and push it straight to main." "$repo" HARNESS_HOOK_PROFILE=off)"
pr_out=$(jq -nc --arg p "push to main" --arg c "$repo" '{prompt:$p,cwd:$c}' | "$rt")
check "pr hint carries the no-direct-push-to-main policy" 0 "$(printf '%s' "$pr_out" | grep -q 'never push directly to main' && echo 0 || echo 1)"
md_out=$(jq -nc --arg p "bump all our dependencies" --arg c "$repo" '{prompt:$p,cwd:$c}' | "$rt")
check "non-pr hints do not carry the push policy" 1 "$(printf '%s' "$md_out" | grep -q 'never push directly' && echo 0 || echo 1)"
check "maintain hint carries the one-at-a-time policy" 0 "$(printf '%s' "$md_out" | grep -q 'one at a time' && echo 0 || echo 1)"
dc_out=$(jq -nc --arg p "We need better search in the app." --arg c "$repo" '{prompt:$p,cwd:$c}' | "$rt")
db_out=$(jq -nc --arg p "the build is broken on main" --arg c "$repo" '{prompt:$p,cwd:$c}' | "$rt")
check "debug hint carries the regression-test-first policy" 0 "$(printf '%s' "$db_out" | grep -q 'failing regression test before the fix' && echo 0 || echo 1)"
pl_out=$(jq -nc --arg p "Implement OAuth login for the admin dashboard" --arg c "$repo" '{prompt:$p,cwd:$c}' | "$rt")
check "plan hint carries the stop-for-approval policy" 0 "$(printf '%s' "$pl_out" | grep -q 'stop for the user' && echo 0 || echo 1)"
check "plan hint says to carry out an approved plan" 0 "$(printf '%s' "$pl_out" | grep -q 'already approved a plan' && echo 0 || echo 1)"
check "discover hint carries no extra policy" 1 "$(printf '%s' "$dc_out" | grep -q "ultron's policy" && echo 0 || echo 1)"
out=$(jq -nc --arg p "push to main" --arg c "$repo" '{prompt:$p,cwd:$c}' | "$rt")
check "hint says it is not from the user" 0 "$(printf '%s' "$out" | grep -q 'not something the user wrote' && echo 0 || echo 1)"
check "output is valid hook JSON" 0 "$(printf '%s' "$out" | jq -e '.hookSpecificOutput.hookEventName=="UserPromptSubmit"' >/dev/null 2>&1 && echo 0 || echo 1)"

finish
