# Herdr TUI

Install the pinned [Herdr release](https://github.com/herdrdev/herdr/releases/tag/v0.9.5)
as the current user on Linux x86-64 or ARM64:

```sh
make -f ai/Makefile herdr
make -f ai/herdr/Makefile verify
```

The installer verifies the release SHA-256, installs `~/.local/bin/herdr`,
and links [config.toml](config.toml) to `~/.config/herdr/config.toml`, or to
the equivalent path under `XDG_CONFIG_HOME`. The `link` target restores
that link independently. An identical local file is backed up beside
the link. Different local settings are kept for review.

From a project directory, start a named session:

```sh
herdr --session aix-test
```

In a Herdr pane, use the Configs shell commands for your usual profiles:

```sh
codex
```

Use `claude` for Claude Code or `codexk` for the Codex `k` account.

Press `Ctrl+B`, then `Q` to detach. Use `herdr session list` to see
sessions and `herdr session attach aix-test` to reconnect. Run
`herdr session stop aix-test` to stop a session and its pane processes.

Herdr starts its user-owned session server on demand. Session state,
sockets, and logs are local to each machine. The shared configuration
keeps on-disk pane history disabled. Native agent resume can use Herdr's
optional agent integrations when configured separately.
