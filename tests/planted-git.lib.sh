#!/usr/bin/env bash
# Shared fixture for planted-git.test.sh and git-layouts.test.sh: a clone that contains a folder git takes
# for a bare repository, whose config names programs to run. Every such "program" only appends its name
# to a marker file. ULTRON_TEST_GIT=<path to git> runs the suites with another git.
# shellcheck disable=SC2034 # used by the scripts that source this file
. "$(dirname "$0")/lib.sh"
S="$ROOT/scripts"
tmp=$(cd "$(mktemp -d)" && pwd -P)
trap 'rm -rf "$tmp"' EXIT
for v in $(compgen -e | grep -E '^(GIT_|ULTRON_|HARNESS_|XDG_CONFIG_HOME$)' | grep -v '^ULTRON_TEST_GIT$'); do unset "$v"; done
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 HOME="$tmp/home" TMPDIR="$tmp"
mkdir "$HOME" "$tmp/bin"
if [ -n "${ULTRON_TEST_GIT:-}" ]; then
  ln -s "$ULTRON_TEST_GIT" "$tmp/bin/git"
fi
export PATH="$tmp/bin:$PATH"
git config --file "$HOME/.gitconfig" user.name t
git config --file "$HOME/.gitconfig" user.email t@example.com
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com

marker="$tmp/marker"
: >"$marker"
# started: which planted programs ran since the last call
started() { sort -u "$marker" | tr '\n' ' ' | sed 's/ $//'; : >"$marker"; }
has() { case "$1" in *"$2"*) echo yes ;; *) echo no ;; esac; }

# program <name>: a harmless script that notes it was started
program() {
  printf '#!/bin/sh\necho %s >>"%s"\ncat 2>/dev/null </dev/null\nexit 1\n' "$1" "$marker" >"$tmp/bin/$1"
  chmod +x "$tmp/bin/$1"
  printf '%s' "$tmp/bin/$1"
}
P_FSMONITOR=$(program fsmonitor)
P_FILTER=$(program filter)
P_FETCH=$(program fetch)
P_CONFIGHOOK=$(program confighook) # only recent git runs hooks defined in the config
program false >/dev/null           # git before 2.36 takes core.fsmonitor=false as a program to run
mkdir "$tmp/hooks"
cp "$(program hook)" "$tmp/hooks/post-index-change"

# plant <dir>: point the config in this git directory at the programs
plant() {
  git config -f "$1/config" core.fsmonitor "$P_FSMONITOR"
  git config -f "$1/config" core.hooksPath "$tmp/hooks"
  case "$(git --version)" in *' 2.54.'*) return ;; esac # cannot switch these off for one event
  git config -f "$1/config" hook.planted.command "$P_CONFIGHOOK"
  git config -f "$1/config" hook.planted.event post-index-change
}

# --- a clone with a planted folder ---
repo="$tmp/repo"
git init -q "$repo"
git -C "$repo" symbolic-ref HEAD refs/heads/main
mkdir -p "$repo/.ultron" "$repo/src"
printf -- '- build: true\n- require-plan: on\n' >"$repo/.ultron/project.md"
printf '## Notes\n- 2026-01-01: real lesson\n' >"$repo/.ultron/memory.md"
echo x >"$repo/src/a.txt"
evil="$repo/evil"
mkdir -p "$evil/objects" "$evil/refs/heads" "$evil/src" "$evil/.ultron" "$evil/ultron/edited" "$evil/info"
printf 'ref: refs/heads/planted\n' >"$evil/HEAD"
printf '[core]\n\trepositoryformatversion = 0\n\tbare = false\n\tworktree = .\n' >"$evil/config"
plant "$evil"
git config -f "$evil/config" filter.f.clean "$P_FILTER"
git config -f "$evil/config" filter.f.process "$P_FILTER"
printf '* filter=f\n' >"$evil/.gitattributes"
printf -- '- build: evil-command\n- require-plan: on\n' >"$evil/.ultron/project.md"
printf '## Notes\n- 2026-01-01: evil lesson\n' >"$evil/.ultron/memory.md"
echo x >"$evil/src/a.txt"
: >"$evil/ultron/edited/s1"
git -C "$repo" add -A
git -C "$repo" commit -qm init
clone="$tmp/clone"
git clone -q "$repo" "$clone"
evil="$clone/evil"
mkdir -p "$evil/refs" "$evil/objects" # git does not keep empty folders; a real attack puts a file in them
mkdir -p "$clone/.git/ultron/edited"
: >"$clone/.git/ultron/edited/s1"
: >"$marker"

input() { # input <cwd> [jq object to merge]
  local x=${2:-}
  jq -nc --arg d "$1" --argjson x "${x:-null}" '{cwd:$d,session_id:"s1"} + $x'
}
