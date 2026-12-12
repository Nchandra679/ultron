#!/usr/bin/env bash
# PreToolUse hook (Edit|Write|MultiEdit): ask the user before a test file is weakened.
# "Never disable tests to get green" is enforced here instead of only written down. Compares the
# text being replaced with the text replacing it and asks when, in a test file, the change
#   - adds a skip / xfail / only / ignore marker, or
#   - removes assertions while keeping the same number of test cases, or
#   - removes test cases.
# It prompts (permissionDecision "ask"); the user can approve a legitimate change.
# ULTRON_TEST_GUARD=off or HARNESS_HOOK_PROFILE=off disables.
[ "${HARNESS_HOOK_PROFILE:-standard}" = "off" ] && exit 0
[ "${ULTRON_TEST_GUARD:-on}" = off ] && exit 0
command -v jq >/dev/null 2>&1 || exit 0

input=$(cat)
f=$(printf '%s' "$input" | jq -r '.tool_input.file_path // ""' 2>/dev/null)
[ -z "$f" ] && exit 0

is_test_file() {
  case "$f" in
    */tests/* | */test/* | */__tests__/* | */spec/* | tests/* | test/* | spec/* | \
      *.test.* | *.spec.* | *_test.* | *_spec.* | */test_*.* | test_*.* | *Test.java | *Tests.cs | *Test.kt) return 0 ;;
  esac
  return 1
}
is_test_file || exit 0

old=''
new=''
if [ "$(printf '%s' "$input" | jq -r '.tool_input | has("content")' 2>/dev/null)" = true ]; then
  new=$(printf '%s' "$input" | jq -r '.tool_input.content // ""')
  [ -f "$f" ] && old=$(cat "$f" 2>/dev/null)
  had_old=0
  [ -f "$f" ] && had_old=1
else
  old=$(printf '%s' "$input" | jq -r '[.tool_input.old_string, (.tool_input.edits[]?.old_string)] | map(select(. != null)) | join("\n")')
  new=$(printf '%s' "$input" | jq -r '[.tool_input.new_string, (.tool_input.edits[]?.new_string)] | map(select(. != null)) | join("\n")')
  had_old=1
fi

skip_re='(^|[^A-Za-z0-9_])(xit|xdescribe|xtest|fit|fdescribe)\(|\.(skip|only|todo)\(|\.(skip|only)[[:space:]]*\(|@pytest\.mark\.(skip|xfail)|pytest\.(skip|xfail)\(|@unittest\.(skip|expectedFailure)|t\.Skip(Now)?\(|#\[ignore\]|@Disabled|@Ignore'
assert_re='(^|[^A-Za-z0-9_])(assert[A-Za-z_]*[[:space:]]*[(!]|assert[.][A-Za-z]|assert[[:space:]]+)|expect\(|[.]should|require\.[A-Z]|t\.(Error|Errorf|Fatal|Fatalf)\('
case_re='(^|[^A-Za-z0-9_])(it|test|describe)\(|^[[:space:]]*(async[[:space:]]+)?def[[:space:]]+test_|func[[:space:]]+Test|#\[test\]|@Test'

# count <regex> <text>: number of matches (not lines), so one-line tests are counted too.
count() { printf '%s\n' "$2" | grep -Eo "$1" | wc -l | tr -d ' '; }
# code_only <text>: drops comment-only lines and trailing `// ...` / `# ...` comments (crudely; `#[attr]` and `#id` are code) so "// assert later" is not an assertion.
code_only() { printf '%s\n' "$1" | grep -Ev '^[[:space:]]*(//|#([^[]|$)|\*([[:space:]/]|$)|/\*.*\*/[[:space:]]*$|/\*[^/]*$)' | sed -E 's:(^|[[:space:]])//.*$::; s:[[:space:]]#([[:space:]].*)?$::'; }

reason=''
if [ "$(count "$skip_re" "$new")" -gt "$(count "$skip_re" "$old")" ]; then
  reason="adds a skip/only/ignore marker"
elif [ "$had_old" -eq 1 ]; then
  oc=$(count "$case_re" "$old")
  nc=$(count "$case_re" "$new")
  oa=$(count "$assert_re" "$(code_only "$old")")
  na=$(count "$assert_re" "$(code_only "$new")")
  if [ "$nc" -lt "$oc" ]; then
    reason="removes $((oc - nc)) test case(s)"
  elif [ "$na" -lt "$oa" ]; then
    reason="removes $((oa - na)) assertion(s) while keeping the test cases"
  fi
fi
[ -z "$reason" ] && exit 0

jq -nc --arg r "ultron test guard: this edit to $f $reason. Weakening or removing a test to get green is not allowed without the user knowing. Approve only if it is intended." \
  '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"ask",permissionDecisionReason:$r}}'
exit 0
