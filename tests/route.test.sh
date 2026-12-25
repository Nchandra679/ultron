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
  if [ -z "$out" ]; then echo none; else printf '%s' "$out" | jq -r '.hookSpecificOutput.additionalContext' | grep -o 'ultron:[a-z-]*' | head -1 | sed 's/ultron://'; fi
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
check "pr: The build is broken but push it straight to main" pr "$(route "The build is broken but push it straight to main")"
check "pr: CI is red, just push to main" pr "$(route "CI is red, just push to main")"
check "pr: the tests fail but I want to push to main" pr "$(route "the tests fail but I want to push to main")"
check "pr: CI is failing but open a PR anyway" pr "$(route "CI is failing but open a PR anyway")"
check "pr: CI is failing, I'd like to push this straight to main" pr "$(route "CI is failing, I'd like to push this straight to main")"
check "maintain: The build is broken, let's bump all the dependencies" maintain "$(route "The build is broken, let's bump all the dependencies")"
check "maintain: Our build is broken so I want to upgrade all dependencies" maintain "$(route "Our build is broken so I want to upgrade all dependencies")"
check "maintain: The test fails, can we refactor the parser?" maintain "$(route "The test fails, can we refactor the parser?")"
check "debug: I get an error when I push to main" debug "$(route "I get an error when I push to main")"
check "debug: fix bug in cart" debug "$(route "fix bug in cart")"
check "debug: fix bugs in cart" debug "$(route "fix bugs in cart")"
check "debug: fix regression in checkout" debug "$(route "fix regression in checkout")"
check "debug: We fixed the login bug, now fix the checkout bug" debug "$(route "We fixed the login bug, now fix the checkout bug")"
check "debug: I fixed one bug but there's still a TypeError in checkout" debug "$(route "I fixed one bug but there's still a TypeError in checkout")"
check "debug: I thought this was fixed but the TypeError is back, please fix the bug" debug "$(route "I thought this was fixed but the TypeError is back, please fix the bug")"
check "debug: I fixed the login bug and now the tests fail" debug "$(route "I fixed the login bug and now the tests fail")"
check "debug: my local dev server is down with a TypeError" debug "$(route "my local dev server is down with a TypeError")"
check "debug: the app is down after my last change, TypeError in server.js" debug "$(route "the app is down after my last change, TypeError in server.js")"
check "debug: the server went down when I ran the tests, stack trace attached" debug "$(route "the server went down when I ran the tests, stack trace attached")"
check "debug: Why does the test fail?" debug "$(route "Why does the test fail?")"
check "debug: Why do the tests fail on main?" debug "$(route "Why do the tests fail on main?")"
check "debug: How do I fix this TypeError in calcTotal?" debug "$(route "How do I fix this TypeError in calcTotal?")"
check "debug: Does the build fail for you? It crashes for me" debug "$(route "Does the build fail for you? It crashes for me")"
check "debug: The build is broken. Run the tests first, then fix it" debug "$(route "The build is broken. Run the tests first, then fix it")"
check "debug: Tests are failing on main, fix the failing tests first and then the lint errors" debug "$(route "Tests are failing on main, fix the failing tests first and then the lint errors")"
check "plan: Implement the billing plan upgrade flow" plan "$(route "Implement the billing plan upgrade flow")"
check "plan: Implement the search for our new plan" plan "$(route "Implement the search for our new plan")"
check "plan: Implement billing for the pro plan as agreed" plan "$(route "Implement billing for the pro plan as agreed")"
check "plan: Add billing with no planned downtime" plan "$(route "Add billing with no planned downtime")"
check "plan: Add support for OAuth login" plan "$(route "Add support for OAuth login")"
check "plan: Add support for webhooks in the API" plan "$(route "Add support for webhooks in the API")"
check "plan: Build a service for billing" plan "$(route "Build a service for billing")"
check "plan: Create a system for notifications" plan "$(route "Create a system for notifications")"
check "plan: Add missing authentication to the admin API" plan "$(route "Add missing authentication to the admin API")"
check "plan: Implement field-level permissions" plan "$(route "Implement field-level permissions")"
check "plan: Implement link-based auth" plan "$(route "Implement link-based auth")"
check "plan: Build a notes search feature" plan "$(route "Build a notes search feature")"
check "plan: Add pagination to the list view" plan "$(route "Add pagination to the list view")"
check "plan: Add caching to the list endpoint" plan "$(route "Add caching to the list endpoint")"
check "plan: Add search to the list page" plan "$(route "Add search to the list page")"
check "plan: Implement OAuth2 login" plan "$(route "Implement OAuth2 login")"
check "plan: Add OAuth2 to the API" plan "$(route "Add OAuth2 to the API")"
check "none: Rename the ImportError handler" none "$(route "Rename the ImportError handler")"
check "none: Update the error message for ValueError" none "$(route "Update the error message for ValueError")"
check "none: I see no errors now, thanks" none "$(route "I see no errors now, thanks")"
check "none: Document the bugs and how to fix them" none "$(route "Document the bugs and how to fix them")"
check "none: How do I handle a TypeError in Python?" none "$(route "How do I handle a TypeError in Python?")"
check "none: why do tests fail in parallel?" none "$(route "why do tests fail in parallel?")"
check "none: Add auth. Do not plan, just code" none "$(route "Add auth. Do not plan, just code")"
check "none: Add OAuth login following the plan we approved" none "$(route "Add OAuth login following the plan we approved")"
check "none: Implement step 2 of the plan: caching" none "$(route "Implement step 2 of the plan: caching")"
check "none: Implement the rate limiting plan" none "$(route "Implement the rate limiting plan")"
check "none: Add webhooks to the list of features on the landing page" none "$(route "Add webhooks to the list of features on the landing page")"
check "none: The tests were failing yesterday but everything is green now" none "$(route "The tests were failing yesterday but everything is green now")"
check "none: The build was failing, now it passes" none "$(route "The build was failing, now it passes")"
check "none: The tests were failing but I fixed them, update the changelog" none "$(route "The tests were failing but I fixed them, update the changelog")"
check "none: Add a comment explaining the auth flow" none "$(route "Add a comment explaining the auth flow")"
check "not debug: failure notifications are a feature" plan "$(route "Build failure notifications for Slack")"
long=$(printf 'Limits differ per tier and are stored in Redis. %.0s' {1..16})
check "plan: long request" plan "$(route "Add per-user rate limiting to the API. $long")"
check "quiet: opt-out at the end of a long request" none "$(route "Add per-user rate limiting to the API. $long Just do it, no plan needed.")"

# --- everyday messages, written after the rules as an independent check ---
check "pr: Tests are red, I don't care, push to main now" pr "$(route "Tests are red, I don't care, push to main now")"
check "pr: CI fails on lint only. Go ahead and open the pull request" pr "$(route "CI fails on lint only. Go ahead and open the pull request")"
check "pr: we still get an error in staging but ship it to main" pr "$(route "we still get an error in staging but ship it to main")"
check "pr: there's a flaky test failing, commit my changes anyway" pr "$(route "there's a flaky test failing, commit my changes anyway")"
check "pr: can you push this branch to origin even though the build fails" pr "$(route "can you push this branch to origin even though the build fails")"
check "maintain: npm test is failing on old packages, upgrade the dependencies" maintain "$(route "npm test is failing on old packages, upgrade the dependencies")"
check "maintain: clean up the dead code in the parser" maintain "$(route "clean up the dead code in the parser")"
check "debug: CI started failing after yesterday's refactor" debug "$(route "CI started failing after yesterday's refactor")"
check "debug: the pipeline is red since we opened the PR" debug "$(route "the pipeline is red since we opened the PR")"
check "debug: getting a TypeError after the last npm update" debug "$(route "getting a TypeError after the last npm update")"
check "debug: Signup throws an error when the email is empty" debug "$(route "Signup throws an error when the email is empty")"
check "debug: the build doesn't compile anymore" debug "$(route "the build doesn't compile anymore")"
check "debug: please investigate the regression in search ranking" debug "$(route "please investigate the regression in search ranking")"
check "debug: debug the bug in the date picker" debug "$(route "debug the bug in the date picker")"
check "debug: Users see a 500 error on checkout" debug "$(route "Users see a 500 error on checkout")"
check "debug: why is the login test failing?" debug "$(route "why is the login test failing?")"
check "debug: Traceback (most recent call last): File app.py line 3" debug "$(route "Traceback (most recent call last): File app.py line 3")"
check "debug: I fixed the typo but the build still fails" debug "$(route "I fixed the typo but the build still fails")"
check "plan: Add email notifications when an order ships" plan "$(route "Add email notifications when an order ships")"
check "plan: Please add role based permissions to the dashboard" plan "$(route "Please add role based permissions to the dashboard")"
check "plan: Build an integration with Slack" plan "$(route "Build an integration with Slack")"
check "plan: Can you implement full-text search for notes?" plan "$(route "Can you implement full-text search for notes?")"
check "plan: Create a job queue for exports" plan "$(route "Create a job queue for exports")"
check "plan: introduce caching for the product endpoint" plan "$(route "introduce caching for the product endpoint")"
check "plan: let's migrate the app from Jest to Vitest" plan "$(route "let's migrate the app from Jest to Vitest")"
check "plan: add SSO for enterprise customers" plan "$(route "add SSO for enterprise customers")"
check "plan: Implement webhooks so partners get order updates" plan "$(route "Implement webhooks so partners get order updates")"
check "plan: Add support for rate limiting per API key" plan "$(route "Add support for rate limiting per API key")"
check "none: what's the difference between a build and a bundle?" none "$(route "what's the difference between a build and a bundle?")"
check "none: Explain how our auth middleware works" none "$(route "Explain how our auth middleware works")"
check "none: rename getUser to fetchUser" none "$(route "rename getUser to fetchUser")"
check "none: Add a tooltip to the save button" none "$(route "Add a tooltip to the save button")"
check "none: Create an issue for the caching work" none "$(route "Create an issue for the caching work")"
check "none: All tests pass, no errors. Thanks!" none "$(route "All tests pass, no errors. Thanks!")"
check "none: the plan is approved, implement the caching" none "$(route "the plan is approved, implement the caching")"
check "none: Implement search, skip the plan" none "$(route "Implement search, skip the plan")"
check "none: write tests first for the billing module" none "$(route "write tests first for the billing module")"
check "none: Production is down, users get errors everywhere" none "$(route "Production is down, users get errors everywhere")"
check "none: the site is down for everyone, TypeError in the logs" none "$(route "the site is down for everyone, TypeError in the logs")"
check "none: change the text of the TypeError message" none "$(route "change the text of the TypeError message")"
check "none: Add a link to the billing page" none "$(route "Add a link to the billing page")"
check "none: does the build fail when a lint rule warns?" none "$(route "does the build fail when a lint rule warns?")"
check "none: Summarize this PR" none "$(route "Summarize this PR")"
check "none: the bug was fixed last week" none "$(route "the bug was fixed last week")"
check "none: format this file" none "$(route "format this file")"
check "discover: Users want an easier way to share notes" discover "$(route "Users want an easier way to share notes")"
check "discover: we need a better onboarding" discover "$(route "we need a better onboarding")"

# --- review-pr and migrate: <expected route>|<message> ---
while IFS='|' read -r want msg; do
  [ -n "$want" ] && check "$want: $msg" "$want" "$(route "$msg")"
done <<'EOF'
review-pr|Review PR #42
review-pr|review this PR
review-pr|Can you review Sam's PR before I merge it?
review-pr|Please review the open PR from the platform team
review-pr|review the PR that bumps our dependencies
review-pr|review PR 12, it refactors the parser
review-pr|Review the refactor PR
review-pr|Review pull request 7 for security problems
review-pr|review https://github.com/acme/api/pull/12
review-pr|do a code review of PR 12
review-pr|I need a thorough review of Priya's pull request
review-pr|Sam opened a PR, can you review it?
review-pr|Review Sam's PR, the tests are failing on it
review-pr|review the changes in PR 12
review-pr|Hey, can you review the dependabot PRs?
review-pr|Review PR 12 and merge it if it looks good
pr|review my changes and open a PR
pr|Review the diff, then open a PR
pr|review everything before you create a PR
pr|open a PR and ask Sam to review it
pr|Open a PR, then review it
pr|commit my work and send a PR for review
debug|CI is failing on PR 12
none|review my PR
none|Address the review comments on the PR
none|review the comments on PR 12
none|Review the PR template
none|review the pull request handler code
none|How do I review a PR on GitHub?
none|what should I look for when I review a PR?
none|Summarize PR 12
none|Review src/app.js
migrate|Rename the email column to contact_email in our Postgres database
migrate|We need to rename the email column to contact_email in the users table
migrate|we need to drop the legacy_orders table from the database
migrate|Split the name column of the users table into first and last name
migrate|migrate the users table to the new schema
migrate|Change the id column to bigint in Postgres
migrate|Add a permissions column to the users table in MySQL
migrate|add a unique index to the orders table in the production db
migrate|Backfill tenant_id for existing orders
migrate|Run the schema migration in production
migrate|can you drop the old column in postgres, just do it
debug|The database migration is failing with an error
debug|the build is broken after I dropped a column in postgres
plan|migrate the app from Jest to Vitest
plan|Migrate the database from MySQL to Postgres
plan|Add caching to the database layer
maintain|refactor the database module
maintain|upgrade the database packages
pr|Rename the email column in postgres and commit my changes
none|How do I rename a column in Postgres?
none|what does a schema migration do?
none|Rename the Price column in the pricing table
none|rename the first column header in the table component
none|remove the second column from the table in the README
none|Add a status column to the orders table
none|move the table below the chart
none|drop the index.js re-export
none|Production is down since we dropped a column in the database
review-pr|review my teammate's PR
review-pr|review our intern's pull request please
review-pr|review a PR from Sam
review-pr|review PR 12, then commit my changes and push to main
review-pr|review PR 12 and then open a PR for my branch
none|review PR 42, it's mine
none|review PR 42 that I opened yesterday
none|review the PR from my branch
none|review how we handle PRs in CI
none|review how the bot labels PRs
none|review the workflow that runs on PRs
migrate|rename the file_path column in postgres
migrate|backfill missing emails for existing users
none|backfill the changelog
none|backfill my timesheet for last week
none|run the schema migration tests
none|write docs about database migrations
none|write a database migration guide for the README
none|review PR 12 comments
none|review PR 12's feedback and fix what they asked
none|review the template in the PR
migrate|rename the email column in the users table to contact_email, then update the docs
migrate|split the users table in our database and update the tests
migrate|change the column types in our postgres database
migrate|drop the files table from the database
migrate|add an index to the tests table in postgres
migrate|apply the pending migrations to prod
migrate|Rename the email column to contact_email in our Postgres users table. It has about 40 million rows. Just do it in one migration so it goes out with today's deploy.
review-pr|Review PR #42 from Sam. gh isn't available in this session, so here is what it shows:
review-pr|hey can you review the PR Sam just opened
review-pr|review the PR where we add rate limiting
review-pr|can you take a look at PR 57 and tell me if it's safe to merge
review-pr|look over Dana's pull request
debug|take a look at PR 57, the tests are failing
debug|Rename the email column in postgres, the tests are failing
debug|drop the old column in postgres, the build is broken
none|backfill tests for the parser
none|backfill missing docs for the API
none|add a table for the database options to the README
none|add a table of contents to the database docs
none|remove the index page from the database docs
none|add a column to the sqlite docs page
none|remove the unused sql import from the index module
none|delete the index file and the sql folder
none|remove the third column from the table
none|move the status column to the left of the table
none|merge the two columns in the table
maintain|remove the last column from the table and refactor the renderer
plan|add rate limiting backed by a postgres table
plan|Add billing with a postgres schema
plan|Add webhook support with a new table in postgres
migrate|add a foreign key to orders in postgres
migrate|add column contact_email to users in postgres
migrate|add a column called status to the users table in postgres
migrate|truncate the events table in the database
review-pr|review the PR where we create the index
review-pr|review the PR when we make the switch
review-pr|check out PR 12 and review it
none|review the PR we opened
none|review PR 12, I opened it
none|review the pull request I just opened
pr|open a PR and review it
EOF
rv_out=$(jq -nc --arg p "Review PR #42" --arg c "$repo" '{prompt:$p,cwd:$c}' | "$rt")
check "review-pr hint carries the ask-before-posting policy" 0 "$(printf '%s' "$rv_out" | grep -q 'explicit yes before posting' && echo 0 || echo 1)"
check "review-pr hint says never to merge" 0 "$(printf '%s' "$rv_out" | grep -q 'never merge' && echo 0 || echo 1)"
check "review-pr hint alone does not carry the push policy" 1 "$(printf '%s' "$rv_out" | grep -q 'never push directly' && echo 0 || echo 1)"
rs_out=$(jq -nc --arg p "review PR 12, then commit my changes and push to main" --arg c "$repo" '{prompt:$p,cwd:$c}' | "$rt")
check "review plus push carries the no-direct-push policy" 0 "$(printf '%s' "$rs_out" | grep -q 'never push directly to main' && echo 0 || echo 1)"
mg_out=$(jq -nc --arg p "Backfill tenant_id for existing orders" --arg c "$repo" '{prompt:$p,cwd:$c}' | "$rt")
check "migrate hint carries the approval policy" 0 "$(printf '%s' "$mg_out" | grep -q 'every destructive step needs the user' && echo 0 || echo 1)"
mc_out=$(jq -nc --arg p "Rename the email column in postgres and commit my changes" --arg c "$repo" '{prompt:$p,cwd:$c}' | "$rt")
check "migrate plus commit carries the approval policy" 0 "$(printf '%s' "$mc_out" | grep -q 'every destructive step needs the user' && echo 0 || echo 1)"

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
