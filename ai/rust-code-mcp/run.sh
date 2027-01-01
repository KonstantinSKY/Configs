#!/usr/bin/env bash
set -euo pipefail
umask 077

action=${1:-client}
default_project=$(realpath -m -- "$HOME/Development/Projects/aixdev")
if [[ "$action" == client ]]; then
    if ! root=$(git rev-parse --show-toplevel 2>/dev/null); then
        printf 'Rust Code MCP must be launched from a Git project.\n' >&2
        exit 1
    fi
    project=$(realpath -e -- "$root")
    if ! grep -Eq '^[[:space:]]*\[mcp_servers\.rust-code-mcp\]' "$project/.codex/config.toml" 2>/dev/null &&
        ! jq -e '.mcpServers["rust-code-mcp"] != null' "$project/.mcp.json" >/dev/null 2>&1; then
        printf 'Rust Code MCP is not configured for %s.\n' "$project" >&2
        exit 1
    fi
else
    project=$(realpath -e -- "${PROJECT:-$default_project}")
    if [[ "$action" == start || "$action" == foreground || "$action" == web-foreground ]]; then
        if ! root=$(git -C "$project" rev-parse --show-toplevel 2>/dev/null) || [[ "$project" != "$root" ]]; then
            printf 'Rust Code MCP requires PROJECT to be a Git root: %s\n' "$project" >&2
            exit 1
        fi
    fi
fi
store=$(realpath -m -- "${STORE:-"$HOME/Development/.rust-code-mcp"}")
if [[ "$project" == / || "$HOME/" == "$project/"* || "$store/" == "$project/"* ||
    "$project/" == "$store/"* ]]; then
    printf 'Rust Code MCP requires a project directory separate from the home and index store.\n' >&2
    exit 1
fi

if [[ "$project" == "$default_project" ]]; then
    project_key=aixdev
else
    checksum=$(printf '%s' "$project" | sha256sum)
    project_key=${checksum:0:24}
fi
web_instance=${RUST_CODE_MCP_WEB_INSTANCE:-}
idle_secs=180
case "$web_instance" in
    web-dev|prod-web)
        project_key="$project_key-$web_instance"
        idle_secs=0
        ;;
    '') ;;
    *) printf 'Unknown Rust Code MCP web instance: %s\n' "$web_instance" >&2; exit 2 ;;
esac
work="$store/$project_key"
runtime="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/rust-code-mcp-$project_key"
socket_name="$project_key.sock"
socket="$runtime/$socket_name"
service=rust-code-mcp-$project_key.service
unit_file="${XDG_CONFIG_HOME:-"$HOME/.config"}/systemd/user/$service"
binary="$store/bin/rust-code-mcp-dfa9486e4d558cff7739658f645ae4c0f9d37e46"
toolchain="$HOME/.rustup/toolchains/nightly-x86_64-unknown-linux-gnu"

active_pid() {
    local pid
    pid=$(jq -er '."child-pid" | select(type == "number" and . > 1)' "$runtime/process.json" 2>/dev/null) || return 1
    [[ -r "/proc/$pid/cmdline" ]] || return 1
    cmp -s "/proc/$pid/cmdline" <(printf '%s\0' /rmc --daemon --socket "/s/$socket_name" --idle-secs "$idle_secs") || return 1
    printf '%s\n' "$pid"
}

report_running() {
    local pid
    pid=$(active_pid) && [[ -S "$socket" ]] || return 1
    printf 'Rust Code MCP daemon PID %s\nProject %s\nSocket %s\n' "$pid" "$project" "$socket"
}

start_daemon() {
    local script log diagnostics deadline
    if report_running; then
        return 0
    fi
    script=$(realpath -e -- "${BASH_SOURCE[0]}")
    if [[ "$project_key" == aixdev && -f "$unit_file" ]]; then
        diagnostics="journalctl --user -u $service"
        systemctl --user start "$service" || return 1
    else
        [[ -x "$binary" && -d "$store/models" ]] || {
            printf 'Run the Rust Code MCP install target first.\n' >&2
            return 1
        }
        mkdir -p -- "$work/state"
        log="$work/state/launcher.log"
        diagnostics=$log
        PROJECT="$project" STORE="$store" /usr/bin/setsid -f "$script" foreground </dev/null >>"$log" 2>&1 || return 1
    fi

    deadline=$((SECONDS + 10))
    while (( SECONDS < deadline )); do
        if active_pid >/dev/null && [[ -S "$socket" ]] &&
            PROJECT="$project" STORE="$store" /usr/bin/timeout 1 \
                python3 -I "${script%/*}/call.py" runtime_status >/dev/null 2>&1; then
            report_running
            return
        fi
        sleep .1
    done
    printf 'Rust Code MCP did not become ready. See %s\n' "$diagnostics" >&2
    return 1
}

case "$action" in
    start)
        start_daemon
        exit
        ;;
    client)
        if [[ -n "$web_instance" ]]; then
            deadline=$((SECONDS + 8))
            until active_pid >/dev/null && [[ -S "$socket" ]]; do
                if (( SECONDS >= deadline )); then
                    printf 'The Rust Code MCP daemon for %s is not running.\n' "$web_instance" >&2
                    exit 1
                fi
                sleep .1
            done
        elif ! active_pid >/dev/null || [[ ! -S "$socket" ]]; then
            start_daemon >&2
        fi
        # Use the shared socket without the upstream in-process fallback.
        exec /usr/bin/socat STDIO "UNIX-CONNECT:$socket"
        ;;
    socket)
        printf '%s\n' "$socket"
        exit
        ;;
    status)
        report_running || { printf 'Rust Code MCP daemon is stopped for %s.\n' "$project"; exit 1; }
        exit
        ;;
    stop)
        if ! pid=$(active_pid); then
            exit 0
        fi
        kill -TERM "$pid" 2>/dev/null || { ! active_pid >/dev/null; exit; }
        deadline=$((SECONDS + 15))
        while (( SECONDS < deadline )); do
            if ! active_pid >/dev/null; then
                exit 0
            fi
            sleep .1
        done
        printf 'Rust Code MCP did not stop after SIGTERM.\n' >&2
        exit 1
        ;;
    web-foreground)
        [[ -n "$web_instance" ]] || { printf 'Set RUST_CODE_MCP_WEB_INSTANCE for web-foreground.\n' >&2; exit 2; }
        ;;
    foreground) ;;
    *) printf 'Usage: %s [start|foreground|stop|status|socket]\n' "$0" >&2; exit 2 ;;
esac

[[ -x "$binary" && -x "$toolchain/bin/cargo" && -d "$store/models" ]] || {
    printf 'Run the Rust Code MCP install target first.\n' >&2
    exit 1
}
mkdir -m 0700 -p -- "$runtime"
mkdir -p -- "$work"/{data,state,cargo/registry,home/.cache/huggingface/hub}
exec 9>"$runtime/start.lock"
flock -w 5 9 || { printf 'Rust Code MCP daemon is already running for this project.\n' >&2; exit 1; }

args=(
    --unshare-net --unshare-pid --as-pid-1 --new-session --clearenv
    --ro-bind /usr /usr --ro-bind /etc/ld.so.cache /etc/ld.so.cache
    --symlink usr/bin /bin --symlink usr/lib /lib --symlink usr/lib64 /lib64
    --proc /proc --dev /dev --tmpfs /tmp
    --ro-bind "$toolchain" /toolchain
    --ro-bind "$binary" /rmc
    --ro-bind "$project" "$project"
    --bind "$work/cargo" /cargo
    --bind "$work/data" /data
    --bind "$work/state" /state
    --bind "$work/home" /home/rmc
    --bind "$runtime" /s
    --ro-bind "$store/models" /models
    --ro-bind "$store/models" /home/rmc/.cache/huggingface/hub
    --setenv HOME /home/rmc --setenv PATH /toolchain/bin:/usr/bin
    --setenv CARGO_HOME /cargo --setenv CARGO_NET_OFFLINE true
    --setenv HF_HOME /models --setenv HF_ENDPOINT http://127.0.0.1:9
    --setenv XDG_DATA_HOME /data --setenv XDG_STATE_HOME /state
    --setenv RMC_EMBEDDING_PROFILE local-cpu-small --setenv RMC_BACKGROUND_SYNC 1
    --setenv RAYON_NUM_THREADS 4
    --setenv RUST_LOG 'warn,rust_code_mcp=info,rmc_server::mcp::sync=info,rmc_server::tools::endpoints::index=info'
    --chdir "$project"
)
if [[ -n "$web_instance" ]]; then
    args+=(--die-with-parent)
fi
shopt -s nullglob
for directory in index src cache; do
    for registry in "$HOME/.cargo/registry/$directory"/index.crates.io-*; do
        if [[ -d "$registry" && ! -L "$registry" ]]; then
            args+=(--ro-bind "$registry" "/cargo/registry/$directory/${registry##*/}")
        fi
    done
done
for name in .agents .aix .aws .claude .codex .git .tools backup db target tmp; do
    if [[ -d "$project/$name" && ! -L "$project/$name" ]]; then
        args+=(--ro-bind "$store/empty" "$project/$name")
    fi
done
for file in "$project"/.env "$project"/.env.*; do
    if [[ -f "$file" && ! -L "$file" ]]; then
        args+=(--ro-bind /dev/null "$file")
    fi
done

exec 3>"$runtime/process.json"
bwrap "${args[@]}" --info-fd 3 -- taskset -c 0-3 /rmc --daemon --socket "/s/$socket_name" --idle-secs "$idle_secs" &
guard=$!
trap 'pid=$(active_pid) && kill -TERM "$pid" || true' INT TERM
printf 'Rust Code MCP: %s\n' "$socket"
wait "$guard"
