# Cargo and sccache on DEV

As sky, with Work and Development mounted, run:

```sh
cd ~/Work/Configs
make -f dev/Makefile restore-cargo
```

This runs `make -f ai/Makefile sccache`. The DEV `restore-rust` target also
runs it when Development is mounted, including after a Rust checkpoint.
The installer reuses the pinned sccache 0.21.0 binary or verifies the release
checksum before installing it. It checks the mount, ownership and permissions.
Existing regular files must match the canonical version or the previous
installer's exact sccache configuration. Backups go in private directories
under `~/.local/state/configs/cargo-*`. Compare conflicting files manually.
Cargo credentials stay in the user's home.

| Link | Source relative to Configs |
| --- | --- |
| `~/.cargo/config.toml` | `rust/cargo-config.toml` |
| `~/.cargo/sccache.toml` | `ai/sccache/sccache.toml` |
| `~/.config/sccache/config` | `ai/sccache/config` |
| `~/.config/systemd/user/sccache.service` | `ai/sccache/sccache.service` |

The user service keeps one foreground server running on
`~/.config/sccache/server.sock`. It checks the disk before starting.
Restore leaves a running server in place and verifies its storage settings.
If a previous on-demand server is still active, allow it to finish before
starting the service. The disk cache is `~/Development/.sccache/cache`,
limited to 100,000,000,000 bytes (reported as 93 GiB).

```sh
systemctl --user status sccache.service
SCCACHE_SERVER_UDS="$HOME/.config/sccache/server.sock" sccache --show-stats
df -T ~/Development/.sccache/cache
```

The DEV shell exports the socket and config paths for interactive commands.
Cargo sets the same paths and enables client-side compilation. The server
keeps client-side mode unset. `SCCACHE_ALLOW_INCREMENTAL=1` preserves
incremental builds but skips caching incremental crates. To test hits, use
two fresh target directories for the same local project with
`CARGO_INCREMENTAL=0 cargo build --locked --offline`. Keep the source
directory, toolchain and flags fixed. The DEV frontend thread count is
currently set to 12 for evaluation.

## AI agents

The shared Codex profile `dev-cargo` extends the workspace policy. Claude
has corresponding filesystem and network rules for its optional sandbox
and explicit Read and Edit denials for Cargo credentials. The extra writable
paths are the sccache store, Cargo registry and Cargo git directories.
Only the sccache socket is listed. Explicit per-run profiles can override
the default. Reload agent sessions after changing settings.

On DEV, Codex CLI 0.180.0 blocks direct Unix socket connections in its
Linux sandbox even with a single socket allowlist. Claude's Linux sandbox
runtime also lacks per-path Unix socket filtering. When the socket probe
gets an access denial, `rustc-wrapper` runs rustc in the same sandbox.
Those compilations do not contribute to sccache statistics. Other errors
are left to sccache. With an accessible socket, the wrapper uses the
shared server. To check the active policy, run from a test project:

```sh
codex sandbox -- cargo check --locked --offline
```
