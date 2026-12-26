#!/usr/bin/env bash
# The hooks start none of the programs in the real repo's git config either, except filters, and they
# keep working in every layout a repo can have.
# shellcheck disable=SC2154 # variables set in planted-git.lib.sh
. "$(dirname "$0")/planted-git.lib.sh"

# --- the user's own config ---
# Programs named by the real repo's config are not needed by the hooks either.
plant "$clone/.git"
echo change >>"$clone/src/a.txt"
git -C "$clone" status --porcelain >/dev/null 2>&1
check "fixture: the real repo's fsmonitor works" yes "$(has "$(started)" fsmonitor)"
out=$(input "$clone" '{"source":"startup"}' | "$S/session-start.sh" 2>/dev/null)
check "status line counts changes without fsmonitor" yes "$(has "$out" "1 uncommitted file")"
input "$clone" '{"trigger":"auto"}' | "$S/handoff.sh" hook-precompact >/dev/null 2>&1
input "$clone" | "$S/gate.sh" hook-stop >/dev/null 2>&1
(cd "$clone" && "$S/gate.sh" status >/dev/null 2>&1)
check "session-start, handoff and gate start no fsmonitor or git hook" "" "$(started)"
git -C "$clone" config --unset core.fsmonitor
git -C "$clone" config --unset core.hooksPath
git -C "$clone" config --remove-section hook.planted 2>/dev/null

# --- layouts that must keep working ---
session() { input "$1" '{"source":"startup"}' | "$S/session-start.sh" 2>/dev/null; }
fp() { (cd "$1" && "$S/gate.sh" fingerprint 2>/dev/null); }
note() { (cd "$1" && "$S/handoff.sh" note add "$2" 2>/dev/null); }

for d in "$clone" "$clone/src"; do
  check "works in ${d#"$tmp/"}" yes "$(has "$(session "$d")" "real lesson")"
  check "fingerprint in ${d#"$tmp/"}" 40 "$(fp "$d" | tr -d '\n' | wc -c | tr -d ' ')"
done
ln -s "$clone/src" "$tmp/link"
check "works through a symlinked folder" yes "$(has "$(session "$tmp/link")" "real lesson")"
mkdir "$clone/src/.git"
check "an empty .git folder is skipped, as git does" yes "$(has "$(session "$clone/src")" "real lesson")"
rmdir "$clone/src/.git"

mkdir "$clone/src/.git"
echo junk >"$clone/src/.git/HEAD"
check "a broken .git folder is skipped, as git does" 40 "$(fp "$clone/src" | tr -d '\n' | wc -c | tr -d ' ')"
rm -rf "$clone/src/.git"

git clone -q "$repo" "$clone/src/nested"
check "a nested repo is used by itself" yes "$(has "$(cd "$clone/src/nested" && "$S/gate.sh" commands)" "$clone/src/nested:")"
git -C "$clone/src/nested" checkout -q --detach
check "also with a detached HEAD" yes "$(has "$(cd "$clone/src/nested" && "$S/gate.sh" commands)" "$clone/src/nested:")"
git config -f "$clone/src/nested/.git/config" core.repositoryformatversion 99
check "a repo that git refuses to open is not swapped for the outer one" "" "$(session "$clone/src/nested")"
rm -rf "$clone/src/nested"

git clone -q "$repo" "$tmp/moved"
git -C "$tmp/moved" config core.worktree "$clone"
check "a .git whose work tree is another folder is not used" "" "$(session "$tmp/moved")"

git -C "$clone" worktree add -q "$tmp/wt" -b feature 2>/dev/null
check "works in a linked worktree" yes "$(has "$(session "$tmp/wt/src")" "real lesson")"
check "a linked worktree keeps its own state" noted. "$(note "$tmp/wt" wt-note)"
check "in its own git directory" yes "$(has "$(cat "$clone"/.git/worktrees/wt/ultron/notes/* 2>/dev/null)" wt-note)"

git init -q "$tmp/super"
git -C "$tmp/super" -c protocol.file.allow=always submodule add -q "$repo" sub 2>/dev/null
check "works in a submodule" yes "$(has "$(session "$tmp/super/sub/src")" "real lesson")"
check "a submodule has a fingerprint" 40 "$(fp "$tmp/super/sub" | tr -d '\n' | wc -c | tr -d ' ')"
mkdir "$tmp/super/.ultron"
cp "$repo/.ultron/project.md" "$tmp/super/.ultron/"
plant "$tmp/super/.git/modules/sub"
started >/dev/null
session "$tmp/super" >/dev/null
fp "$tmp/super" >/dev/null
check "a submodule's config starts nothing from the parent repo" "" "$(started)"

git init -q --separate-git-dir "$tmp/sep.git" "$tmp/sep"
cp -R "$repo/.ultron" "$tmp/sep/"
check "works with a separate git directory" yes "$(has "$(session "$tmp/sep")" "real lesson")"

git clone -q --bare "$repo" "$tmp/proj/.bare" 2>/dev/null
echo 'gitdir: ./.bare' >"$tmp/proj/.git"
git -C "$tmp/proj" worktree add -q "$tmp/proj/main" main 2>/dev/null
check "works in a worktree of a bare repo" yes "$(has "$(session "$tmp/proj/main")" "real lesson")"
check "a bare repo itself stays silent" "" "$(session "$tmp/proj/.bare")"

mv "$tmp/sep/.git" "$tmp/sep.gitfile"
check "GIT_DIR is honoured" yes "$(has "$(GIT_DIR="$tmp/sep.git" GIT_WORK_TREE="$tmp/sep" session "$tmp/sep")" "real lesson")"
check "GIT_DIR is honoured by gate" 40 "$(GIT_DIR="$tmp/sep.git" GIT_WORK_TREE="$tmp/sep" fp "$tmp/sep" | tr -d '\n' | wc -c | tr -d ' ')"
mkdir "$tmp/none"
check "outside a repo the hook is silent" "" "$(session "$tmp/none")"
check "a missing folder is silent" "" "$(session "$tmp/gone")"

# a lazy fetch of a missing object starts the program the config names for the connection
git -C "$clone" worktree remove --force "$tmp/wt" 2>/dev/null
git -C "$clone" config remote.origin.promisor true
git -C "$clone" config remote.origin.url ssh://example.invalid/x
git -C "$clone" config core.sshCommand "$P_FETCH"
git -C "$clone" reset -q --hard
seq 1 50 >"$clone/old.txt"
git -C "$clone" add old.txt
git -C "$clone" commit -qm old
b=$(git -C "$clone" rev-parse HEAD:old.txt)
git -C "$clone" mv old.txt new.txt
echo more >>"$clone/new.txt"
git -C "$clone" add new.txt
rm -f "$clone/.git/objects/${b:0:2}/${b:2}"
started >/dev/null
git -C "$clone" status --porcelain >/dev/null 2>&1
check "fixture: a missing object makes plain git status fetch" fetch "$(started)"
check "changes are still counted when an object is missing" yes "$(has "$(session "$clone")" "2 uncommitted files")"
input "$clone" '{"trigger":"auto"}' | "$S/handoff.sh" hook-precompact >/dev/null 2>&1
check "session hooks do not fetch" "" "$(started)"
check "the handoff counts them too" yes "$(has "$(cat "$clone/.git/ultron/handoff.s1.md")" "2 uncommitted file(s)")"

# Some protections only show with one version of git, or on a terminal: check that git gets them all.
# shellcheck disable=SC2030,SC2031
got=$(
  . "$S/safe-git.sh"
  git() { echo "$GIT_NO_LAZY_FETCH $GIT_ALLOW_PROTOCOL $*"; }
  sgit x
)
check "git gets every protection" "1 : --no-pager -c core.fsmonitor= -c core.hooksPath=/dev/null -c hook.post-index-change.enabled=false -c safe.bareRepository=explicit x" "$got"

finish
