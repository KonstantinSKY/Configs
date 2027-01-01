# AST-grep

From the Configs root, run `make -f ai/Makefile ast-grep`. The target installs
AST-grep 0.51.4 into `~/.local/bin/ast-grep` from the official Linux release
for x86-64 or ARM64 with glibc. It checks the archive SHA-256 before extracting
the binary. It uses the existing `curl`, `sha256sum` and `unzip` commands.
The distribution archive also ships an `sg` launcher. The installer only
extracts `ast-grep`, leaving the system group command `sg` available.
See the [official release](https://github.com/ast-grep/ast-grep/releases/tag/0.51.4).

## Skill

The [shared Skill](skill/ast-grep/SKILL.md) contains the tool selection policy
and common commands. Its [references](skill/ast-grep/references/) contain the
maintainers' full walkthrough and rule reference, pinned to
[ast-grep/agent-skill at eeaf83b](https://github.com/ast-grep/agent-skill/tree/eeaf83b410a230308f611dccdb8c701c1c667e20/ast-grep/skills/ast-grep)
under the [upstream MIT license](https://github.com/ast-grep/ast-grep/blob/main/LICENSE).

- Codex default, K and M discover it in their existing shared `skills` folder.
  Use `/skills` to verify discovery or `$ast-grep` to invoke the Skill.
- Claude default, K, M and S use the local `ast-grep@configs-ast-grep` plugin.
  Its only resource is the Skill. Use `/ast-grep:ast-grep` to invoke it.
  Ordinary AX Claude launches forward enabled account plugins with their
  existing permissions. Protected routines apply their separate configuration.
- Gemini CLI discovers the same Skill through `~/.gemini/skills/ast-grep`.
  The installer creates this link for a future Gemini CLI installation.
- Herdr launches regular terminal sessions, including the user's existing
  agent profiles. The CLI is available on the existing shell PATH.

## Searching

```bash
ast-grep run --lang rust --pattern '$VALUE.unwrap()' crates/
rg -n -F -- 'api_listen_port' settings.toml
```

Use Rust Code MCP for resolved Rust symbols and references when available.
RTK 1.4.0 groups and may limit the ordinary AST-grep text preview. For exact
results, use JSON or the RTK proxy. JSON line indices start at zero.

```bash
ast-grep run --lang rust --pattern '$VALUE.expect($$$ARGS)' --json=stream crates/ \
  | jq -r '"\(.file):\(.range.start.line + 1)"'
rtk proxy ast-grep run --lang rust --pattern '$VALUE.unwrap()' crates/
```

## Disable or uninstall

To disable the Claude Skill for all profiles linked to the shared settings,
set `enabledPlugins["ast-grep@configs-ast-grep"]` to `false` in
`ai/claude/shared/settings.json` and start a fresh session. For full removal,
uninstall the plugin and remove its local marketplace from each existing
Claude profile, then remove any remaining key for this plugin from the
shared settings.

```bash
for profile in .claude .claude-k .claude-m .claude-s; do
    [ -d "$HOME/$profile" ] || continue
    export CLAUDE_CONFIG_DIR="$HOME/$profile"
    "$HOME/.local/bin/claude" plugin uninstall ast-grep@configs-ast-grep --scope user
    "$HOME/.local/bin/claude" plugin marketplace remove configs-ast-grep
done
unset CLAUDE_CONFIG_DIR
```

Remove the Gemini link and local executable if they still point to this
installation. Remove the Configs Codex link to stop discovery for the linked
Codex accounts. These actions leave the account settings and other skills in
place.

```bash
unlink "$HOME/.gemini/skills/ast-grep"
unlink ai/codex/shared/skills/ast-grep
rm -- "$HOME/.local/bin/ast-grep"
```
