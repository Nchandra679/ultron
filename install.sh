#!/usr/bin/env bash
# Installs rules (plugins can't ship rules). Skills/agents/commands/hooks come via the plugin.
set -e
here="$(cd "$(dirname "$0")" && pwd)"
dest="$HOME/.claude/rules/ultron"
mkdir -p "$dest"
cp -R "$here/rules/common" "$dest/"
echo "Rules installed to $dest"
echo "Now inside Claude Code run:"
echo "  /plugin marketplace add $here"
echo "  /plugin install ultron@ultron"
