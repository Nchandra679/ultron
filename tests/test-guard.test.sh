#!/usr/bin/env bash
# Tests scripts/test-guard.sh: asks before test files are weakened, stays quiet otherwise.
. "$(dirname "$0")/lib.sh"
guard="$ROOT/scripts/test-guard.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/tests"

# run <json> [env...] -> "ask" or "quiet"
run() {
  local out
  out=$(printf '%s' "$1" | env "${@:2}" "$guard" 2>/dev/null)
  case "$out" in *'"permissionDecision":"ask"'*) echo ask ;; *) echo quiet ;; esac
}
edit() { jq -nc --arg f "$1" --arg o "$2" --arg n "$3" '{tool_input:{file_path:$f,old_string:$o,new_string:$n}}'; }
write() { jq -nc --arg f "$1" --arg c "$2" '{tool_input:{file_path:$f,content:$c}}'; }

t="$tmp/tests/foo.test.js"
check "edit: adds it.skip" ask "$(run "$(edit "$t" "it('a', () => {})" "it.skip('a', () => {})")")"
check "edit: adds xit" ask "$(run "$(edit "$t" "it('a', f)" "xit('a', f)")")"
check "edit: adds .only" ask "$(run "$(edit "$t" "it('a', f)" "it.only('a', f)")")"
check "edit: pytest skip marker" ask "$(run "$(edit "$tmp/tests/test_a.py" "def test_a():" "@pytest.mark.skip
def test_a():")")"
check "edit: go t.Skip" ask "$(run "$(edit "$tmp/tests/a_test.go" "func TestA(t *testing.T) {" "func TestA(t *testing.T) {
t.Skip(\"later\")")")"
check "edit: removes an assertion, keeps the test" ask "$(run "$(edit "$t" "it('a', () => { expect(x).toBe(1); expect(y).toBe(2); })" "it('a', () => { expect(x).toBe(1); })")")"
check "edit: removes a whole test case" ask "$(run "$(edit "$t" "it('a', () => { expect(x).toBe(1); })
it('b', () => { expect(y).toBe(2); })" "it('a', () => { expect(x).toBe(1); })")")"
check "edit: assertion swapped for a comment containing 'assert'" ask "$(run "$(edit "$t" "it('a', () => { expect(x).toBe(1); })" "it('a', () => { // assert later
})")")"
check "edit: python assert kept is quiet" quiet "$(run "$(edit "$tmp/tests/test_a.py" "def test_a():
    assert x == 1" "def test_a():
    assert x == 2")")"
check "edit: removes testify assert.Equal" ask "$(run "$(edit "$tmp/tests/a_test.go" "func TestA(t *testing.T) {
assert.Equal(t, 1, a)
assert.Equal(t, 2, b)" "func TestA(t *testing.T) {
assert.Equal(t, 1, a)")")"
check "edit: URL in a string is not a comment" quiet "$(run "$(edit "$t" "it('a', () => { expect(get('http://x')).toBe(1); expect(b).toBe(2); })" "it('a', () => { expect(get('http://y')).toBe(1); expect(b).toBe(2); })")")"
check "edit: rust one-line test loses an assert" ask "$(run "$(edit "$tmp/tests/a.rs" "#[test] fn t() { assert_eq!(a, b); assert_eq!(c, d); }" "#[test] fn t() { assert_eq!(a, b); }")")"
check "edit: assert after a block comment is still counted" ask "$(run "$(edit "$t" "/* note */ expect(x).toBe(1); expect(y).toBe(2);" "/* note */ expect(x).toBe(1);")")"
check "edit: strengthening a test is quiet" quiet "$(run "$(edit "$t" "it('a', () => { expect(x).toBe(1); })" "it('a', () => { expect(x).toBe(1); expect(y).toBe(2); })")")"
check "edit: adding a test is quiet" quiet "$(run "$(edit "$t" "it('a', f)" "it('a', f)
it('b', f)")")"
check "edit: unrelated change to a test is quiet" quiet "$(run "$(edit "$t" "const a = 1" "const a = 2")")"
check "edit: a skip that was already there is quiet" quiet "$(run "$(edit "$t" "it.skip('a', f) // old" "it.skip('a', f) // reworded")")"
check "edit: non-test file is quiet" quiet "$(run "$(edit "$tmp/src/app.js" "x" "it.skip('a', f)")")"
check "edit: ULTRON_TEST_GUARD=off is quiet" quiet "$(run "$(edit "$t" "it('a', f)" "xit('a', f)")" ULTRON_TEST_GUARD=off)"
check "edit: profile off is quiet" quiet "$(run "$(edit "$t" "it('a', f)" "xit('a', f)")" HARNESS_HOOK_PROFILE=off)"

multi=$(jq -nc --arg f "$t" '{tool_input:{file_path:$f,edits:[{old_string:"it(\"a\", f)",new_string:"xit(\"a\", f)"}]}}')
check "multiedit: adds xit" ask "$(run "$multi")"

printf "it('a', () => { expect(1).toBe(1); expect(2).toBe(2); })\n" >"$t"
check "write: fewer assertions than the file on disk" ask "$(run "$(write "$t" "it('a', () => { expect(1).toBe(1); })")")"
check "write: same content is quiet" quiet "$(run "$(write "$t" "it('a', () => { expect(1).toBe(1); expect(2).toBe(2); })")")"
check "write: new test file without skips is quiet" quiet "$(run "$(write "$tmp/tests/new.test.js" "it('a', () => { expect(1).toBe(1); })")")"
check "write: new test file with a skip asks" ask "$(run "$(write "$tmp/tests/new2.test.js" "it.skip('a', f)")")"

finish
