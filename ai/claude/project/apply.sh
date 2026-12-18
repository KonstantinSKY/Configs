#!/usr/bin/env bash
# Apply the shared Claude/Codex project setup to one project directory.
# Safe to run again: every step only adds what is missing or merges.
#
# usage: apply.sh [--new] [DIR]        (DIR defaults to the current directory)
#   --new   also create AGENTS.md from the template when it is missing
#   KIND=rust|code|docs overrides the detected kind:
#     rust  a Cargo.toml in the project (root or two levels down)
#     code  another stack (package.json, pyproject.toml, go.mod, Swift, Makefile)
#     docs  none of these: only .gitignore and agent docs, no settings.json
#
# What it sets up:
#   .gitignore             tracks .claude/, .mcp.json, AGENTS.md, CLAUDE.md;
#                          ignores only .claude/settings.local.json (personal)
#   AGENTS.md / CLAUDE.md  Codex reads AGENTS.md; CLAUDE.md is a link to it
#   .claude/settings.json  coding plugins + routine permissions (merged)
#   .claude/hooks/         rustfmt-edited.sh, for Rust projects
#   .codex/               project MCP, command rules and Rust hook
#   .mcp.json              the aix MCP server, for AIX projects (.<name>.aix)
set -euo pipefail

here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
new=0
if [ "${1:-}" = --new ]; then new=1; shift; fi
dir=$(cd -- "${1:-.}" && pwd -P)
cd "$dir"
name=$(basename "$dir")
log() { printf '  %s\n' "$*"; }
command -v jq >/dev/null || { echo "apply.sh: jq is required" >&2; exit 1; }

kind=${KIND:-}
if [ -z "$kind" ]; then
  if [ -f Cargo.toml ] || [ -n "$(find . -mindepth 2 -maxdepth 3 -name Cargo.toml -not -path '*/target/*' -print -quit)" ]; then
    kind=rust
  else
    kind=docs
    for f in package.json pyproject.toml go.mod Package.swift Makefile ./*.xcodeproj; do
      if [ -e "$f" ]; then kind=code; break; fi
    done
  fi
fi
echo "Claude/Codex project setup: $name ($kind)"

# 1. .gitignore
touch .gitignore
before=$(cat .gitignore)
sed -i -E '/^\/?\.claude\/?$/d; /^\/?\.codex\/?$/d; /^\.mcp\.json$/d; /^(AGENTS|CLAUDE)\.md$/d' .gitignore
if ! grep -qxF '.claude/settings.local.json' .gitignore; then
  [ -s .gitignore ] && [ -n "$(tail -c1 .gitignore)" ] && echo >> .gitignore
  printf '\n# Personal Claude settings; .claude/settings.json is shared\n.claude/settings.local.json\n' >> .gitignore
fi
if [ "$kind" != docs ] && ! grep -qxF '/.codex/local/' .gitignore; then
  printf '\n# Personal Codex files\n/.codex/local/\n' >> .gitignore
fi
[ "$before" = "$(cat .gitignore)" ] || log ".gitignore updated"
if git ls-files --error-unmatch .claude/settings.local.json >/dev/null 2>&1; then
  git rm -q --cached .claude/settings.local.json
  log "untracked .claude/settings.local.json (personal)"
fi

# 2. AGENTS.md (Codex) and CLAUDE.md -> AGENTS.md (Claude)
if [ ! -e AGENTS.md ] && [ "$new" = 1 ]; then
  sed "s/{{NAME}}/$name/g" "$here/AGENTS.md.template" > AGENTS.md
  log "AGENTS.md created from template"
fi
if [ -e AGENTS.md ] && [ ! -e CLAUDE.md ] && [ ! -L CLAUDE.md ]; then
  ln -s AGENTS.md CLAUDE.md
  log "CLAUDE.md -> AGENTS.md"
fi
[ -e AGENTS.md ] || log "note: no AGENTS.md yet (run with --new for a template)"

[ "$kind" = docs ] && exit 0
command -v python3 >/dev/null || { echo "apply.sh: Python 3.11+ is required" >&2; exit 1; }

# 3. .claude/settings.json
mkdir -p .claude
[ -f .claude/settings.json ] || echo '{}' > .claude/settings.json
plugins='{"context7@anthropic-plugin-directory": true, "feature-dev@claude-plugins-official": true}'
allow='["Bash(git status *)","Bash(git diff *)","Bash(git log *)","Bash(git show *)","Bash(git describe *)",
 "Bash(git rev-list *)","Bash(git ls-files *)","Bash(git check-ignore *)","Bash(git --no-pager *)",
 "Bash(git fetch *)","Bash(git pull *)","Bash(git add *)","Bash(git commit *)","Bash(git push *)",
 "Bash(git switch *)","Bash(git branch *)","Bash(git stash *)",
 "Bash(gh pr *)","Bash(gh run *)","Bash(gh repo view *)","Bash(rg *)"]'
hooks='{}'
if [ "$kind" = rust ]; then
  plugins=$(jq -c '. + {"rust-analyzer-lsp@claude-plugins-official": true}' <<<"$plugins")
  allow=$(jq -c '. + ["Bash(cargo check *)","Bash(cargo build *)","Bash(cargo test *)","Bash(cargo clippy *)",
   "Bash(cargo tree *)","Bash(cargo metadata *)","Bash(cargo audit *)","Bash(cargo deny *)","Bash(cargo fmt *)",
   "Bash(cargo +nightly fmt *)","Bash(rustfmt *)","Bash(rustc --version)","Bash(rustup show *)","Bash(rustup toolchain *)"]' <<<"$allow")
  mkdir -p .claude/hooks
  cmp -s "$here/rustfmt-edited.sh" .claude/hooks/rustfmt-edited.sh || {
    install -m 755 "$here/rustfmt-edited.sh" .claude/hooks/rustfmt-edited.sh
    log "hook .claude/hooks/rustfmt-edited.sh installed"
  }
  hooks='{"PostToolUse":[{"matcher":"Edit|Write|MultiEdit","hooks":[{"type":"command","command":"\"$CLAUDE_PROJECT_DIR\"/.claude/hooks/rustfmt-edited.sh","timeout":30}]}]}'
fi
# A project that builds an MCP server also gets mcp-server-dev.
if ls -d crates/*mcp* >/dev/null 2>&1 || grep -rqsE '^(rmcp|mcp)[[:space:]]*=' --include=Cargo.toml . 2>/dev/null; then
  plugins=$(jq -c '. + {"mcp-server-dev@claude-plugins-official": true}' <<<"$plugins")
fi
# Make targets that only build, check or format, when this Makefile has them.
if [ -f Makefile ]; then
  # "test t: ## ..." declares several names; skip variable assignments (":=").
  targets=$(grep -E '^[a-zA-Z][a-zA-Z0-9_ -]*:([^=]|$)' Makefile | cut -d: -f1 | tr ' ' '\n' | sort -u || true)
  for t in check status help fmt fmt-check test test-fast clippy lint audit deny deps-unused check-arch check-wasm ci package-check; do
    if grep -qx "$t" <<<"$targets"; then allow=$(jq -c --arg r "Bash(make $t *)" '. + [$r]' <<<"$allow"); fi
  done
fi
tmp=$(mktemp)
jq --argjson p "$plugins" --argjson a "$allow" --argjson h "$hooks" '
  .enabledPlugins = ($p + (.enabledPlugins // {}))
  | .permissions.allow = (((.permissions.allow // []) + $a) | unique)
  | if $h == {} then . else .hooks = ((.hooks // {}) + $h) end
' .claude/settings.json > "$tmp"
if cmp -s "$tmp" .claude/settings.json; then rm -f "$tmp"; else cat "$tmp" > .claude/settings.json; rm -f "$tmp"; log ".claude/settings.json updated"; fi

# 4. .mcp.json: the aix server for AIX-managed projects
if ls .*.aix >/dev/null 2>&1; then
  [ -f .mcp.json ] || echo '{"mcpServers":{}}' > .mcp.json
  tmp=$(mktemp)
  jq '.mcpServers.aix //= {"type":"stdio","command":"/bin/bash","args":["/home/sky/Work/Configs/ai/codex/aix-mcp-dev.sh"]}' .mcp.json > "$tmp"
  if cmp -s "$tmp" .mcp.json; then rm -f "$tmp"; else cat "$tmp" > .mcp.json; rm -f "$tmp"; log ".mcp.json: aix added"; fi
fi

# 5. Codex MCP, shell rules, and Rust hook.
python3 "$here/codex-project.py" "$here" "$kind" "$allow"
