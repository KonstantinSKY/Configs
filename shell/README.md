# Shell layer

One shell configuration for every machine, loaded by both bash and zsh.

```text
shell/
  rc          shared settings for all machines
  gui.rc      additions for machines with a graphical session
  server.rc   additions for machines without one
  Makefile    status, link, verify
```

## How it loads

```text
~/.bashrc or ~/.zshrc
  -> shell/rc
       shared: paths, editor, helpers, t1..t5/tm/tl, AIX, claude/codex, pass, upd
       -> gui.rc     if /usr/share/xsessions or /usr/share/wayland-sessions exists
       -> server.rc  otherwise (plus Proxmox aliases when pveversion exists)
       -> powerlevel10k (zsh only, when installed)
       -> ~/.config/configs/local.rc (optional, machine-local, not in git)
```

The class is detected on every start and exported as `CONFIGS_SHELL_CLASS`.
Aliases for programs that are not installed are harmless.

`Projects` opens `~/Development/Projects` on DEV. Use `project <name>` to open
a checkout, or `aixdev`, `efsp`, `ccp`, and `swp` (`sky_wallet`) for the existing shortcuts. `AIX` opens
`~/Development/AIX`. These shortcuts change directories on DEV and open an SSH
shell there from other machines. The `aix` command and its `s`, `m`, and `a`
shortcuts run on DEV, preserving the project when called from a corresponding
directory on `~/Work`.

When the AI CLI is installed in `~/.local/bin`, `ai admin`, `ai project` and
`ai manager` pass their arguments to the CLI. Use `ai project current` to check
the active project before launching its manager. `ai status` and `ai help` use
the Configs AI Makefile.

From any directory on EOS, use `aiweb` to open both AI web tunnels to DEV in
one terminal. Use `webdev` for [the preview](http://127.0.0.1:8089/) or
`webprod` for [the published site](http://127.0.0.1:8088/) alone. The matching
Makefile commands are `ai web`, `ai web-dev` and `ai web-prod`.

Keep the terminal open while browsing. `aiweb` and `webdev` attach to the
`ai-web-dev` tmux session on DEV, starting `make web-dev` if needed. After a
disconnect, repeat the same command on EOS. Use Ctrl+B then D to detach and
leave the preview running. Ctrl+C stops the preview. For `webprod`, Ctrl+C
closes the tunnel.

tmux is never started automatically: use `t1`..`t5`, `tm <session>` to attach
to any named session, and `tl` to list sessions. AIX creates its own tmux
sessions when started from a plain shell. `upd` and `updf` run the system
update in a tmux session named `upd`, so a dropped ssh (for example when the
update restarts tailscaled) does not leave apt or pacman hanging; run `upd`
again to attach to an update that is still in progress.

Use `h` for Herdr, `h sl` to list sessions, and `h aw TARGET --until done` to
wait for an agent. The [Herdr shortcut RFC](../docs/rfcs/0001-herdr-shell-shortcuts.md)
lists all shortcuts.

## Zed on the shared Work filesystem

The `z` function opens projects and AIX in `~/Development` on DEV over SSH
Remote (`ssh://dev-ts/...`). Old paths under `~/Work/Projects` and `~/Work/AIX`
resolve to the corresponding DEV paths. Shared paths under `~/Work` keep their
path on DEV. Set `Z_REMOTE_HOST` to select the SSH host.

On EOS, `make -f zed/Makefile remote` installs Zed 1.33.0 in
`~/.local/opt/zed-remote` for SSH sessions. This version has a matching
server on DEV. The SSH profile in `~/.local/share/zed-remote` links to
`zed/settings.json` and keeps its own session history. The launcher disables
automatic updates for this copy. Local launches use the system editor.

When DEV is unreachable, `z` reports a failure for a DEV project. Shared and
local paths can fall back to local Zed through `zl`. On DEV, `z` opens paths
locally. `zl` uses `ZED_FILE_WATCHER_MODE=poll`. Polling
detects changes made by another VM on the shared Work filesystem even when the
local kernel sends no file-change event. The variable applies only to that Zed
invocation; it is not exported into the rest of the shell.

`z ai`, `z aixdev`, `z efsp`, `z ccp`, and `z sky_wallet` open projects on DEV.
Their aliases are `zai`, `zaixdev`, `zefsp`, `zccp`, and `zwal`, respectively.
Use an explicit relative path such as `z ./ccp`
to open a local file with a shortcut name. `z` opens the current directory,
and `z a.txt b.txt` opens several files in one call.
`VISUAL` is `zeditor --wait`, so `git commit` and `crontab -e` wait until the
file is closed in Zed.
After changing the function, open a new terminal or source `shell/gui.rc`.
Fully quit an already running Zed before starting it through `z`: a CLI
invocation can otherwise forward to the existing process with its old watcher
mode. Direct `zeditor` and desktop-menu launches do not use this function.

## Install

```bash
make -f shell/Makefile status
make -f shell/Makefile link
```

`link` writes this block to `~/.bashrc`, and to `~/.zshrc` when zsh exists:

```sh
# >>> configs shell >>>
export CONFIGS_SHELL_DIR="/home/sky/Work/Configs/shell"
[ -r "$CONFIGS_SHELL_DIR/rc" ] && . "$CONFIGS_SHELL_DIR/rc"
# <<< configs shell <<<
```

It replaces the old `custom shell config` block that loaded `zsh/rc`, keeps a
backup of each changed file, and does nothing when the file is already current.
No sudo is needed.

The login shell must be bash or zsh; fish does not read these files.

## Private settings

Configs is a public repository. Keep anything tied to private directories
in `~/.config/configs/local.rc`, not here.
