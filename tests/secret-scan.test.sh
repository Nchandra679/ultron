#!/usr/bin/env bash
# Tests scripts/secret-scan.sh in both modes:
#   PostToolUse: scans the file on disk
#   PreToolUse:  scans the content about to be written
# Fake secrets are assembled at run time so this file does not trip the scanner itself.
. "$(dirname "$0")/lib.sh"
scan="$ROOT/scripts/secret-scan.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

rep() { printf "%${2}s" '' | tr ' ' "$1"; } # rep <char> <count>

aws="AKIA""ABCDEFGHIJKLMNOP"
aws_doc="AKIAIOSFODNN7""EXAMPLE"
gh="ghp_""$(rep a 36)"
ghpat="github_pat_""$(rep b 30)"
sk="sk-""$(rep e 40)"
slack="xox""b-1234567890-abcdefgh"
goog="AIza""$(rep f 35)"
stripe="sk_live_""$(rep c 24)"
jwt="eyJ""hbGciOiJIUzI1NiJ9.eyJ""zdWIiOiIxMjM0NTY3ODkwIn0.abcdefghijk"
azure="AccountKey=""$(rep d 44)"
pkey="-----BEGIN RSA PRIVATE ""KEY-----"
pw="pass""word = \"correcthorsebattery\""
tok="api_""key: 'abcd1234efgh5678ijkl'"

# post <name> <expected> <filename> <content>
post() {
  printf '%s\n' "$4" >"$tmp/$3"
  got=0
  jq -nc --arg f "$tmp/$3" '{hook_event_name:"PostToolUse",tool_input:{file_path:$f}}' \
    | "$scan" >/dev/null 2>&1 || got=$?
  check "post: $1" "$2" "$got"
}

# pre <name> <expected> <filename> <field> <content>   (field: content|new_string)
pre() {
  got=0
  jq -nc --arg f "$tmp/$3" --arg k "$4" --arg c "$5" \
    '{hook_event_name:"PreToolUse",tool_input:({file_path:$f}+{($k):$c})}' \
    | "$scan" >/dev/null 2>&1 || got=$?
  check "pre: $1" "$2" "$got"
}

# --- providers are caught after the write ---
post "aws key" 2 a.py "key = '$aws'"
post "github token" 2 a.js "const t = '$gh'"
post "github fine-grained pat" 2 a.js "const t = '$ghpat'"
post "openai/anthropic style key" 2 a.env "KEY=$sk"
post "slack token" 2 a.txt "$slack"
post "google api key" 2 a.json "{\"k\":\"$goog\"}"
post "stripe live key" 2 a.rb "k = '$stripe'"
post "jwt" 2 a.txt "$jwt"
post "azure account key" 2 a.cfg "$azure"
post "private key" 2 a.pem "$pkey"
post "password assignment" 2 a.py "$pw"
post "api key assignment" 2 a.yml "$tok"

# --- ...and before the write ---
pre "write with aws key" 2 a.py content "key = '$aws'"
pre "edit with github token" 2 a.py new_string "t = '$gh'"
pre "write with password assignment" 2 a.py content "$pw"
pre "write with private key" 2 a.pem content "$pkey"

# --- things that must be allowed ---
post "plain code" 0 a.py "print('hello')"
post "env lookup" 0 a.py 'password = os.environ["DB_PASSWORD"]'
post "placeholder password" 0 a.py 'password = "YOUR_PASSWORD_HERE"'
post "angle-bracket placeholder" 0 a.yml 'api_key: "<your-api-key-here>"'
post "xxxx placeholder" 0 a.py 'token = "xxxxxxxxxxxxxxxx"'
post "interpolated" 0 a.sh 'token="${GITHUB_TOKEN_VALUE_HERE}"'
post "aws documented example key" 0 a.txt "$aws_doc"
post "short password" 0 a.py 'password = "abc"'
post ".example file is skipped" 0 .env.example "KEY=$sk"
post ".lock file is skipped" 0 a.lock "$aws"
post "markdown: assignment examples are fine" 0 a.md "$pw"
post "markdown: real provider key is not" 2 a.md "$aws"
pre "write clean content" 0 a.py content "print('hello')"
pre "write placeholder" 0 a.py content 'password = "YOUR_PASSWORD_HERE"'
pre "no content (e.g. delete)" 0 a.py content ""
pre "markdown assignment" 0 a.md content "$pw"

# --- identifiers and look-alike names are not secrets ---
post "camelCase name with message-key value" 0 a.js 'const csrfToken = "meta-csrf-token-name"'
post "dotted message key" 0 a.js 'token: "auth.token.expired"'
post "bypass is not pass" 0 a.py 'bypass = "abcd1234efgh5678"'

# --- ...but real values still are, even with look-alike names or trailing comments ---
post "token with a real-looking value" 2 a.js 'const csrfToken = "aB3dE5gH7jK9mN1p"'
post "prefixed pass name" 2 a.py 'db_pass = "abcd1234efgh5678"'
post "bare pass name" 2 a.py 'pass: "abcd1234efgh5678"'
post "trailing comment does not excuse the value" 2 a.py "$pw  # see the example above"
post "placeholder in another assignment on the line" 2 a.py "$pw; other = 'YOUR_VALUE_HERE'"
pre "write: kebab identifier" 0 a.js content 'token: "meta-csrf-token-name"'

# --- non-file / disabled ---
got=0
jq -nc '{hook_event_name:"PostToolUse",tool_input:{file_path:"/nonexistent/file"}}' | "$scan" >/dev/null 2>&1 || got=$?
check "missing file" 0 "$got"

printf '%s\n' "$aws" >"$tmp/off.py"
got=0
jq -nc --arg f "$tmp/off.py" '{hook_event_name:"PostToolUse",tool_input:{file_path:$f}}' \
  | HARNESS_HOOK_PROFILE=off "$scan" >/dev/null 2>&1 || got=$?
check "profile off disables the scan" 0 "$got"

finish
