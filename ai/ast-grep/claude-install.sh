#!/usr/bin/env bash
set -euo pipefail

claude="$HOME/.local/bin/claude"
[[ -x "$claude" ]] || exit 0
marketplace=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
work=$(mktemp -d)
trap 'rm -f -- "$work/.claude/settings.local.json"; rmdir -- "$work/.claude" "$work" 2>/dev/null || true' EXIT
cd -- "$work"
export CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1
for profile in .claude .claude-k .claude-m .claude-s; do
    [[ -d "$HOME/$profile" ]] || continue
    export CLAUDE_CONFIG_DIR="$HOME/$profile"
    "$claude" plugin marketplace add "$marketplace" --scope local
    "$claude" plugin install ast-grep@configs-ast-grep --scope user
done
