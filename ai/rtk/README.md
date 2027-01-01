# RTK

This module installs the pinned [RTK OSS release](https://github.com/rtk-ai/rtk/releases/tag/v1.4.0)
on Linux x86-64 and ARM64. It verifies the archive SHA-256 and installs
`rtk` into `~/.local/bin` as the current user.

From the Configs root, install the binary and all configuration links:

```sh
make -f ai/Makefile rtk
make -f ai/rtk/Makefile verify
```

To update an existing installation to the version selected in Configs:

```sh
make -f ai/Makefile rtk-update
```

For a new stable release, update the version and both archive checksums in
[Makefile](Makefile) and review the version and cases in
[hook-check.toml](hook-check.toml). The update verifies the archive and tests
both agents' hook rewrites in a temporary home before replacing the binary.
It prints the path to the saved previous binary for rollback. The daily
`make user-update` continues to update the AI agents through their installers.

- `~/.config/rtk/config.toml` (or the equivalent under `XDG_CONFIG_HOME`)
  links to [config.toml](config.toml) and enables the shared Claude Code hook
  on this machine.
- Each Codex account's `hooks.json` links to [codex-hooks.json](codex-hooks.json).
- Each Claude account's `settings.json` links to the
  [shared Claude settings](../claude/shared/settings.json).
- When Claude Code is installed, the installer registers and enables the local
  [RTK Bash plugin](claude-marketplace) for each Claude profile. AIX carries
  enabled plugins into ordinary Claude sessions when it generates their
  settings. To register the plugin on a machine with working RTK links, run
  `make -f ai/rtk/Makefile claude-plugin` from Configs. The registration is
  per user and requires no sudo.

`make -f ai/rtk/Makefile link` restores the links for an installed RTK. For
matching existing settings, it saves a local backup before replacing the
path with a link. If a local file has different settings, the installer
stops before replacing links so those settings can be reviewed.

Both agents have a `PreToolUse` hook for shell commands. Claude's
[wrapper](claude-hook.py) returns the rewritten input for the normal Claude
permission checks. It serves both direct and AIX-launched Claude sessions.
Start a new session to load the settings. Review the
Codex hook in `/hooks` if it is pending. The
[shared Codex rules](../codex/shared/rules/rtk.rules) carry over approvals
for the supported RTK forms of selected Git, Cargo, and ripgrep commands.
RTK's savings database stays on the local machine. Use `rtk gain` for totals
and `rtk gain --history` for individual commands. RTK can filter output even
when a sandbox prevents it from writing to that database.

Run `make check` from the Configs root or from `ai/rtk`. The target verifies
the links and dry-runs each case in [hook-check.toml](hook-check.toml) against
both agents. Cases sample each rule in the
[RTK rewrite registry](https://github.com/rtk-ai/rtk/blob/v1.4.0/src/discover/rules.rs)
and each [built-in filter](https://github.com/rtk-ai/rtk/tree/v1.4.0/src/filters),
plus common aliases, combined commands, and forms that stay unchanged. The
target prints each decision and returns an error for an unexpected result.
It passes the command strings to `rtk hook check` without running them. It also
probes the Claude wrapper for rewrites that leave the permission decision to
Claude.
Update the cases alongside the pinned RTK version.

To check whether the Codex hook would filter a command, or to get its full
output for one run:

```sh
rtk hook check --agent codex -- 'cargo test'
rtk bypass cargo test
```
