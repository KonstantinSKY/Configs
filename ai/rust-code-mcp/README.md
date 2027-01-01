# Rust Code MCP on DEV

The AIXDev setup uses upstream Rust Code MCP 0.1.0 at commit
`dfa9486e4d558cff7739658f645ae4c0f9d37e46`. Upstream has no published release
or tag. The installer checks the Linux x86-64 binary built for the DEV pilot
and the five files for the ONNX model against their recorded SHA-256 hashes.
Reuse those artifacts or review the hashes for a differently built binary.

```bash
make -f ai/rust-code-mcp/Makefile install BINARY=/path/to/rust-code-mcp MODELS=/path/to/hub-cache
make -f ai/rust-code-mcp/Makefile configure
```

On DEV, the verified binary and model cache are already under
`~/Development/.rust-code-mcp/{bin,models}`. The data and private daemon logs
are under `~/Development/.rust-code-mcp/aixdev/{data,state}`. Native Cargo
metadata uses existing registry files read-only and a separate writable Cargo
home. Project sources are read-only. The daemon has its own process and
network namespaces and a limited CPU affinity. The model cache is mounted
at both paths used by upstream for offline embeddings and chunk tokenization.

## Run

Each project's daemon starts on demand when an MCP client connects. AIXDev
uses a static systemd user service for this on DEV. Install the unit with
`make -f ai/rust-code-mcp/Makefile install-service`. Like the other projects,
AIXDev starts when a client connects and exits after idle time.

The manual background command returns once the MCP socket answers. The
`daemon` target is an alias for `start`. Use `foreground` to run in the
current terminal for diagnostics.

```bash
make -C ~/Work/Configs -f ai/rust-code-mcp/Makefile start
```

Open `codex`, `codexk`, `codexm` or a Claude alias from a configured project.
Existing sessions may need a restart or an MCP reconnect. Clients apply their
existing project trust and approval settings. The working directory must be
inside a Git project with Rust Code MCP registered in its project settings.

`project.toml` is the shared source for the entries generated in
`.codex/config.toml` and `.mcp.json`.

Project MCP configuration is never added automatically. Run the following commands explicitly when Rust Code MCP is needed for a project.

To apply the Codex entry to projects under `PROJECTS_ROOT`, update their
existing Claude files, and install the launcher on this machine, run:

```bash
make -f ai/rust-code-mcp/Makefile project-link project-configs
```

The launcher resolves the Git project from the client's working directory.
It uses one isolated daemon and one persistent index for each canonical
project root. Other projects store their data in
`~/Development/.rust-code-mcp/<project-hash>/`. AIXDev keeps its existing
socket and index directory. Make targets accept `PROJECT=/path/to/repo`
when operating on another project.

The launcher uses the existing `socat` binary to pass stdio through the
daemon's private Unix socket. A missing socket triggers a start of the
shared daemon. The daemon exits after approximately three minutes with no
clients. For service logs use `journalctl --user -u rust-code-mcp-aixdev`.
The manual fallback logs to
`~/Development/.rust-code-mcp/aixdev/state/launcher.log`.
Allow time for the first CPU index of AIXDev. The index target waits up to
45 minutes and subsequent runs reuse the stored file stamps and vectors.

```bash
make -f ai/rust-code-mcp/Makefile status
make -f ai/rust-code-mcp/Makefile index
make -f ai/rust-code-mcp/Makefile stop
```

AIX launches Codex with the base account settings and trusted project
configuration, so the project TOML can also register this MCP for AIX Codex
tasks. AIX Claude uses a strict explicit server list. The project
`.mcp.json` serves direct Claude sessions in that case.

## Inspect and measure

The local protocol command calls the daemon without going through an LLM.

```bash
python3 -I ai/rust-code-mcp/call.py runtime_status
python3 -I ai/rust-code-mcp/call.py find_definition '{"symbol_name":"build_codex_command","exact":true}'
python3 -I ai/rust-code-mcp/call.py build_hypergraph
```

The graph can be reused until its source fingerprint changes. Upstream can
retain a stale navigation context after an edit. Restart the daemon if a
freshly indexed symbol is missing from definition results.
The native background indexer tracks AIXDev after a `search` or
`index_codebase` request in that daemon process. A lookup through
`get_similar_code` against an existing index can answer without registering
background sync. Run the index target after startup when the session needs
background updates even before its first hybrid search.

Compare the same model and question in fresh direct sessions with and without
the server. Record tool calls, total input tokens, cached input tokens,
elapsed time and whether the answer found the required symbol or edge. Use
Codex's final `token_count` event or Claude's per-message `usage` fields.
Include a definition lookup, a cross-crate usage lookup, and a call graph.
Keep the initial indexing cost separate from steady-state queries.

## Remove the integration

Stop the user unit with
`systemctl --user stop rust-code-mcp-aixdev.service` and stop any
manual daemon with the Make target. Remove the installed unit copy from the
user's systemd unit directory and run `systemctl --user daemon-reload`.
Remove the `[mcp_servers.rust-code-mcp]` table from the project's
`.codex/config.toml` and the `rust-code-mcp` entry from its `.mcp.json`.
If a Claude account has a local registration, remove it from that project
with `CLAUDE_CONFIG_DIR=<account-directory> claude mcp remove --scope local rust-code-mcp`.
The installed artifacts and persistent indexes are in `~/Development/.rust-code-mcp`.
Claude's deny rules for this server are in `ai/claude/shared/settings.json`.
