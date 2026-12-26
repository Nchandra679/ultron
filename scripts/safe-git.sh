#!/usr/bin/env bash
# Sourced by the hook scripts: find the repository and call git without running code that came with it.
#
# A cloned repo can contain a folder that git takes for a bare repository, with a config that names
# programs to run. Git picks that folder when it is started inside it. It cannot contain a .git entry,
# because git refuses to track one, so repo_top looks for .git itself and git is started only from there.
#
#   repo_top <dir>    sets TOP to the nearest folder at or above <dir> that has a .git entry
#   find_repo <dir>   sets ROOT (top of the work tree) and GITDIR; fails if there is no usable repo.
#                     With GIT_DIR set, that repo is used, as git does.
#   sgit <args...>    git, without starting programs named in the config of the repo or the user:
#     core.fsmonitor=       run whenever the index is read. Empty, not false: git before 2.36 runs "false"
#     core.hooksPath, hook.post-index-change.enabled
#                           that hook runs whenever the index is written. The second is for hooks
#                           defined in the config (git 2.54); it has no effect before git 2.55
#     --no-pager            pager.<command> and core.pager
#     GIT_NO_LAZY_FETCH, GIT_ALLOW_PROTOCOL
#                           in a partial clone a missing object is fetched, which can start
#                           core.sshCommand, a remote helper or a credential helper. The first
#                           needs git 2.45; the second is a list of allowed protocols, here empty
#     safe.bareRepository   git 2.38 and later: never pick up a bare repository by looking around
# Not covered: filter.<name>.clean and .process, which `status` and `add` run for files that
# .gitattributes assigns to them. Git LFS and git-crypt need them for a correct result (without its
# filter, git-crypt files would be stored unencrypted). A clone cannot bring its own: they come only
# from the user's config or the repo's own .git/config.

sgit() {
  GIT_NO_LAZY_FETCH=1 GIT_ALLOW_PROTOCOL=: git --no-pager -c core.fsmonitor= -c core.hooksPath=/dev/null \
    -c hook.post-index-change.enabled=false -c safe.bareRepository=explicit "$@"
}

# is_git_folder <dir>: close to git's own test for a repository: HEAD names a ref or a commit, objects and refs exist.
is_git_folder() {
  local h=''
  [ -d "$1/objects" ] && [ -d "$1/refs" ] || return 1
  [ -L "$1/HEAD" ] && return 0
  [ -f "$1/HEAD" ] || return 1
  IFS= read -r h 2>/dev/null <"$1/HEAD"
  [[ $h =~ ^(ref:[[:space:]]*refs/|[0-9a-fA-F]{40}) ]]
}

repo_top() {
  local d
  d=$(CDPATH='' cd -- "${1:-.}" 2>/dev/null && pwd -P) || return 1
  # Git also walks past a .git folder that is not a repository, such as an empty one.
  while [ ! -f "$d/.git" ] && ! is_git_folder "$d/.git"; do
    [ -n "$d" ] || return 1
    d=${d%/*}
  done
  TOP=${d:-/}
}

find_repo() {
  if [ -n "${GIT_DIR:-}" ]; then
    ROOT=$(sgit -C "${1:-.}" rev-parse --show-toplevel 2>/dev/null) || return 1
    GITDIR=$(sgit -C "$ROOT" rev-parse --absolute-git-dir 2>/dev/null)
    [ -n "$GITDIR" ]
    return
  fi
  repo_top "${1:-.}" || return 1
  # Fails when git refuses this repo, for example because another user owns it.
  ROOT=$(sgit -C "$TOP" rev-parse --show-toplevel 2>/dev/null) || return 1
  GITDIR=$(sgit -C "$TOP" rev-parse --absolute-git-dir 2>/dev/null) || return 1
  # Git must have used the .git found above, not a planted repository or another work tree.
  [ "$ROOT" -ef "$TOP" ] || return 1
  [ ! -d "$TOP/.git" ] || [ "$GITDIR" -ef "$TOP/.git" ]
}
