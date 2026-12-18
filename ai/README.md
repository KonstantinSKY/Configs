# AI agents

Claude Code and Codex, with several accounts each, set up the same way on
every machine (Arch and Debian families).

```text
ai/
  Makefile                 install, accounts, status, verify
  claude/shared/           settings and folders shared by every Claude account
  claude/profiles/         tracked claude.json/settings snapshots (claude/Makefile)
  claude/statusline-command.sh
  codex/shared/            config.toml, rules, skills shared by every Codex account
  gemini/                  Gemini CLI shell rules
  herdr/                   Herdr TUI installer and shared settings
  rtk/                     RTK installer, settings, and Codex hooks
```

## Install

```bash
make -f ai/Makefile install-agents   # claude + codex into ~/.local/bin
make -f ai/Makefile install          # the same, plus Codex rules and verify
```

The official installers are used on every distro (`claude.ai/install.sh`,
`chatgpt.com/codex/install.sh`). They need no sudo and run no system upgrade.
Claude updates itself in the background; Codex only reports a new version. An agent that is already in `~/.local/bin` is
left alone. Run as the normal user, never with sudo.

Update both agents on this machine (every account uses the same program, so
all of them get the new version):

```bash
make -f ai/Makefile update
```

`update` then runs `prune-codex`, which deletes old Codex package releases in
every account (`<CODEX_HOME>/packages/*/releases/`) and keeps the current
release and the one before it. Codex never removes old `app-server-daemon`
releases itself (~0.5 GB each, per account). Only binaries live there; sessions,
history and logins are untouched. A release a running process uses is kept.
Preview with `make -f ai/Makefile prune-codex DRY_RUN=1`.

`update` always installs into the default dirs, even when started from an
account alias. Do not run `codex update` from `codexk`/`codexm`: with
their `CODEX_HOME` the new version would be stored inside that account dir.

AUR packages (`claude-code`, `openai-codex-bin`) are no longer used. Where
they are still installed, they sit in `/usr/bin` next to the official copy.

Run `make -f ai/Makefile rtk` to install RTK and link the configuration for
its Claude Code and Codex hooks. See [RTK](rtk/README.md) for the link
destinations and verification command.

Run `make -f ai/Makefile herdr` to install Herdr TUI and link its shared
settings. See [Herdr](herdr/README.md) for verification and session commands.

## Accounts

Each account is a separate config dir. The program is the same; the shell
aliases in `shell/rc` pick the dir:

```text
account   Codex                     Claude
default   ~/.codex      codex       ~/.claude      claude
k         ~/.codex-k    codexk      ~/.claude-k    claude-k
m         ~/.codex-m    codexm      ~/.claude-m    claude-m
s         -             -           ~/.claude-s    claude-s
```

An interactive start from a plain terminal opens a tmux session named after
the alias (`claude-k`, then `claude-k-2`, ...), so a closed window or a dropped
ssh does not end the agent; reattach with `tmux attach -t claude-k`. Inside
Herdr or tmux, for one-shot commands (`claude -p`, `codex exec`, `login`, `update`,
`--version`), or when output is piped, the agent runs directly.
`command codex` skips the wrapper.

```bash
make -f ai/Makefile accounts   # create all dirs, link them to the shared config
make -f ai/Makefile logins     # which accounts still need a login
make -f ai/Makefile status     # binaries, links, logins (read-only)
```

`accounts` links these entries in every account dir to one shared copy, so a
change applies to every account on every machine:

- Codex: `config.toml`, `rules/`, `skills/` -> `codex/shared/`
- Claude: `settings.json`, `settings.local.json`, `commands/`, `agents/`,
  `skills/`, `rules/` -> `claude/shared/`, plus `statusline-command.sh`

Keep machine-local project trust and account overrides in each account’s
`dev.config.toml`, outside this repository. The shell aliases select that
profile when it exists. For direct CLI calls, pass `--profile dev`. Run
`make -f ai/Makefile verify-codex-configs` to check that the three account
`config.toml` paths still point to the shared file.

Existing files are kept as `<name>.backup.<date>`. A real `skills/` folder is
merged into the shared one before it is replaced by the link.

Log in to each account once per machine by starting it (`codexk`, then
`claude-m` and `/login`, and so on). Logins stay local: never copy, link, or
commit `auth.json`, `.credentials.json`, `.claude.json` (`oauthAccount`),
histories, sessions, caches, or SQLite state. Sharing a login between
machines breaks it when one of them refreshes the token.

The exception is a long-lived token from `claude setup-token`: it is never
refreshed, so one token per account can serve several machines. When
`<account dir>/.oauth-token` exists (a file, or a link to private storage
outside this repository), the `claude`/`claude-k`/... aliases pass it as
`CLAUDE_CODE_OAUTH_TOKEN` for that launch only, and it wins over `/login`.
Remove the file to go back to `/login`. Never commit or print it.

## Project setup

`claude/project/` is the per-project template that Claude and Codex share:

- `AGENTS.md` (from `AGENTS.md.template`) is the instruction file; Codex reads
  it, and `CLAUDE.md` is a link to it, so both agents read the same text.
- `.claude/settings.json`: coding plugins (context7, feature-dev; Rust adds
  rust-analyzer-lsp; MCP server projects add mcp-server-dev), routine
  permissions (git, gh, rg, cargo, and the project's own check/fmt/test make
  targets), and for Rust a hook that formats each edited `.rs` file with the
  project's rustfmt setup (`rustfmt-edited.sh`).
- `.mcp.json`: the `aix` MCP server for AIX projects (a `.<name>.aix` marker),
  alongside any existing project MCP servers.
- `.codex/config.toml`: project MCP servers and their tool approvals. The
  template keeps existing project overrides in this file.
- `.codex/rules/project.rules`: Git, GitHub CLI, ripgrep, Cargo and declared
  Make targets. Put hand-written rules in a separate `.rules` file.
- `.codex/hooks.json`: Rust projects use the shared formatting script for
  files edited through `apply_patch`. Review the hook in `/hooks` when Codex
  first discovers it. The same script handles Claude edits.
- `.gitignore`: shared project settings are tracked. Personal files go in
  `.claude/settings.local.json` or `.codex/local/`.

Project setup requires `jq` and Python 3.11 or newer. Codex loads project
settings when the repository is trusted. If Context7 needs authorization,
run `codex mcp login context7` from a configured project using the desired
account alias, then follow the browser login.

New projects get them automatically: `make new` (projects/Makefile)
creates `AGENTS.md`, `CLAUDE.md` and the base settings, and picking a stack
(`make rust` from the selector, or `make -f rust/Makefile create`) adds the
stack layer. For an existing project, or after the template changes:

```bash
make -f ai/Makefile claude-project P=<dir> [NEW=1]   # NEW=1 adds AGENTS.md from the template
make -f ai/Makefile claude-project-all               # configured repos under ~/Development/Projects
```

Reapplying the template refreshes the generated block in the Codex config and
the shared project rules. Keep project overrides outside that block.

## Shared files are written by the agents

Codex can write user settings and TUI approvals into the linked shared files.
Review changes before committing. Put trust paths for new projects in the
local profile and project rules in the project itself.
