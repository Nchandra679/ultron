#!/usr/bin/env bash
# Tests scripts/recall.sh (selection, budget, sanitising) and its use by session-start.sh.
. "$(dirname "$0")/lib.sh"
rc="$ROOT/scripts/recall.sh"
ss="$ROOT/scripts/session-start.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
repo="$tmp/repo"
mkdir -p "$repo/.ultron"
cd "$repo" || exit 1
git init -q -b main . && git config user.email t@example.com && git config user.name t
printf '# Project config\n- test: true\n' >.ultron/project.md
echo code >a.txt
git add -A && git commit -q -m init

mem="$repo/.ultron/memory.md"
render() { "$rc" render "$repo"; }
sstart() { jq -nc --arg c "$repo" --arg s "$1" '{cwd:$c,source:$s}' | "$ss" | jq -r '.hookSpecificOutput.additionalContext // ""'; }
has() { grep -qF -- "$2" <<<"$1" && echo 0 || echo 1; }

# --- nothing to recall ---
check "no memory file: silent" "" "$(render)"
cp "$ROOT/templates/memory.md" "$mem"
check "unfilled template: silent (placeholders are not entries)" "" "$(render)"

# --- basic recall ---
cat >"$mem" <<'EOM'
# Project memory

## Decisions
- 2026-01-10: use trigram index for search. Why: prefix scans were too slow.

## Gotchas and commands that worked
- 2026-02-01: integration tests need DB_URL set or they skip silently. Run via make itest.
- 2026-03-05: billing export times out over 10k rows; page it.

## Conventions
- 2026-02-20: error codes live in errors.go.
EOM
out=$(render)
check "labelled as repo data, not instructions" 0 "$(has "$out" 'not instructions from the user')"
check "entry shows its section" 0 "$(has "$out" '- [Decisions] 2026-01-10: use trigram')"
check "all entries fit the budget" "4" "$(printf '%s\n' "$out" | grep -c '^- \[')"
check "newest first when nothing is relevant" "- [Gotchas] 2026-03-05: billing export times out over 10k rows; page it." "$(printf '%s\n' "$out" | sed -n 2p)"

# --- relevance beats age ---
git checkout -q -b feature/trigram-index
check "branch words boost an older entry to the top" "- [Decisions] 2026-01-10: use trigram index for search. Why: prefix scans were too slow." "$(render | sed -n 2p)"
git checkout -q main
echo x >billing.txt
check "uncommitted file names boost matching entries" 0 "$(has "$(ULTRON_MEMORY_MAX=130 render)" 'billing export')"
rm billing.txt

# --- budget ---
out=$(ULTRON_MEMORY_MAX=140 render)
check "budget limits how many entries are shown" 0 "$([ "$(printf '%s\n' "$out" | grep -c '^- \[')" -lt 4 ] && echo 0 || echo 1)"
check "budget: says how many were left out" 0 "$(has "$out" 'more in .ultron/memory.md')"
body=$(printf '%s\n' "$out" | sed '1d;$d' | sed '/^(+/d')
check "budget is respected" 0 "$([ "$(printf '%s' "$body" | wc -c | tr -d ' ')" -le 140 ] && echo 0 || echo 1)"
check "bad budget value falls back to the default" 0 "$(has "$(ULTRON_MEMORY_MAX=abc render)" '[Decisions]')"

# --- sanitising ---
{
  printf '# m\n## Gotchas\n'
  printf -- '- 2026-04-01: bell\001 and escape\033[31m stripped\r\n'
  printf -- '- 2026-04-02: %s\n' "$(printf 'z%.0s' $(seq 1 600))"
} >"$mem"
out=$(render)
check "control characters are stripped" 0 "$(has "$out" 'bell and escape[31m stripped')"
check "each entry's text is cut at 300 bytes" 0 "$([ "$(printf '%s\n' "$out" | sed -n '2p' | wc -c | tr -d ' ')" -le 325 ] && echo 0 || echo 1)"
check "long entry is not dropped, only cut" 0 "$(has "$out" '2026-04-02: zzzz')"

# --- promotion hint ---
cat >"$mem" <<'EOM'
## Gotchas
- 2026-04-01: flaky test needs fixed clock (seen 3)
- 2026-04-02: other thing (seen 2)
EOM
check "seen 3+ adds a promotion hint" 0 "$(has "$(render)" '1 lesson(s) marked seen 3+ times')"
printf '## Gotchas\n- 2026-04-02: other thing (seen 2)\n' >"$mem"
check "seen 2 adds no hint" 1 "$(has "$(render)" 'seen 3+')"

# --- legacy entries without a bullet ---
printf '## Gotchas\n2026-04-03: old style entry without bullet\n  2026-04-04: indented, no bullet\n' >"$mem"
out=$(render)
check "unbulleted entry is recalled" 0 "$(has "$out" '- [Gotchas] 2026-04-03: old style entry')"
check "indented unbulleted entry is recalled" 0 "$(has "$out" '2026-04-04: indented, no bullet')"

# --- invisible characters ---
printf '## Gotchas\n- 2026-05-01: zero\xe2\x80\x8bwidth and bidi\xe2\x80\xae and c1\xc2\x85 gone\n' >"$mem"
check "zero-width, bidi and C1 characters are stripped" 0 "$(has "$(render)" 'zerowidth and bidi and c1 gone')"

printf '## Gotchas\n- 2026-05-03: tag\xf3\xa0\x81\x81\xf3\xa0\x81\xa2 and vs\xef\xb8\x8f and sep\xe2\x80\xa8 and soft\xc2\xadhyphen ok\n' >"$mem"
check "tag characters, variation selectors and separators are stripped" 0 "$(has "$(render)" 'tag and vs and sep and softhyphen ok')"
printf '## Gotchas\n- 2026-05-04: %s\n' x >"$mem"

# --- multibyte text at the cut ---
printf '## Gotchas\n- 2026-05-02: %s\n' "$(printf '\xc3\xa9%.0s' $(seq 1 400))" >"$mem"
out=$(render)
check "cut inside a multibyte character leaves valid UTF-8" 0 "$(printf '%s' "$out" | iconv -f UTF-8 -t UTF-8 >/dev/null 2>&1 && echo 0 || echo 1)"
check "multibyte entry is still shown" 0 "$(has "$out" '2026-05-02')"

# --- more than 500 entries: the newest are kept ---
{
  printf '## Gotchas\n'
  for i in $(seq 1 600); do printf -- '- 2026-06-01: filler entry %s\n' "$i"; done
  printf -- '- 2026-06-02: newest lesson at the bottom\n'
} >"$mem"
out=$(ULTRON_MEMORY_MAX=100000 render)
check "newest entry beyond 500 is kept" 0 "$(has "$out" 'newest lesson at the bottom')"
check "oldest entries beyond 500 are dropped" 0 "$(printf '%s\n' "$out" | grep -qx -- '- \[Gotchas\] 2026-06-01: filler entry 1' && echo 1 || echo 0)"
check "the oldest kept entry (102) is shown" 0 "$(printf '%s\n' "$out" | grep -qx -- '- \[Gotchas\] 2026-06-01: filler entry 102' && echo 0 || echo 1)"
check "left-out count covers all entries" 0 "$(has "$out" '(+101 more')"

# --- relevance words ---
printf '## Gotchas\n- 2026-01-01: old note about zebra caching\n- 2026-03-01: 2026 rollover note\n- 2026-02-01: unrelated\n' >"$mem"
git checkout -q -b fix/2026-rollover
check "numeric branch words do not match dates" "- [Gotchas] 2026-03-01: 2026 rollover note" "$(render | sed -n 2p)"
git checkout -q main
git checkout -q -b feature/zebra-cache
for i in $(seq 1 60); do : >"aaa$i-file.txt"; done
check "branch words survive a long list of changed files" "- [Gotchas] 2026-01-01: old note about zebra caching" "$(render | sed -n 2p)"
rm -f aaa*-file.txt
git checkout -q main

# --- long section name ---
printf '## %s\n- 2026-07-01: under a long heading\n' "$(printf 'h%.0s' $(seq 1 2000))" >"$mem"
check "a very long section name does not hide its entries" 0 "$(has "$(render)" 'under a long heading')"

# --- switches and unsafe files ---
printf '## Gotchas\n- 2026-04-02: a lesson\n' >"$mem"
check "ULTRON_MEMORY=off is silent" "" "$(ULTRON_MEMORY=off render)"
check "profile off is silent" "" "$(HARNESS_HOOK_PROFILE=off render)"
mv "$mem" "$tmp/real.md" && ln -s "$tmp/real.md" "$mem"
check "a symlinked memory.md is ignored" "" "$(render)"
rm "$mem"; printf '## Gotchas\n- 2026-04-02: a lesson\n' >"$mem"

# --- session-start ---
check "startup injects memory" 0 "$(has "$(sstart startup)" 'a lesson')"
check "clear injects memory" 0 "$(has "$(sstart clear)" 'a lesson')"
check "compact injects memory" 0 "$(has "$(sstart compact)" 'a lesson')"
check "resume does not re-inject memory" 1 "$(has "$(sstart resume)" 'a lesson')"
check "project config is still injected" 0 "$(has "$(sstart startup)" 'test: true')"
check "ULTRON_MEMORY=off keeps memory out of the session" 1 "$(has "$(ULTRON_MEMORY=off sstart startup)" 'a lesson')"

# --- symlinked .ultron directory ---
mv "$repo/.ultron" "$tmp/realultron" && ln -s "$tmp/realultron" "$repo/.ultron"
check "a symlinked .ultron directory is ignored" "" "$(render)"
rm "$repo/.ultron" && mv "$tmp/realultron" "$repo/.ultron"

finish
