#!/usr/bin/env bash
# Format each Rust file named by a Claude edit or a Codex patch.
set -u

payload=$(cat)
cwd=$(jq -r '.cwd // empty' <<<"$payload")
cwd=${cwd:-$PWD}
root=${CLAUDE_PROJECT_DIR:-$(git -C "$cwd" rev-parse --show-toplevel 2>/dev/null)}
[ -n "$root" ] || exit 0
root=$(realpath -e -- "$root") || exit 0

toolchain=$(sed -nE 's/^RUSTFMT_TOOLCHAIN[[:space:]]*[:?]?=[[:space:]]*([^[:space:]#]+).*/\1/p' "$root/Makefile" 2>/dev/null | head -n1)
if [ -z "$toolchain" ] && grep -qsE '^unstable_features[[:space:]]*=[[:space:]]*true' "$root/rustfmt.toml" "$root/.rustfmt.toml"; then
    toolchain=nightly
fi

format_file() {
    local file=$1 dir edition= config_path= tmp
    local -a args=()
    case "$file" in *.rs) ;; *) return ;; esac
    case "$file" in /*) ;; *) file="$cwd/$file" ;; esac
    file=$(realpath -e -- "$file") || return
    [[ "$file" == "$root/"* && -f "$file" ]] || return

    dir=$(dirname -- "$file")
    while :; do
        if [ -z "$edition" ]; then
            edition=$(sed -nE 's/^edition[[:space:]]*=[[:space:]]*"([0-9]+)".*/\1/p' "$dir/Cargo.toml" 2>/dev/null | head -n1)
        fi
        if [ -z "$config_path" ] && { [ -f "$dir/rustfmt.toml" ] || [ -f "$dir/.rustfmt.toml" ]; }; then
            config_path=$dir
        fi
        [ "$dir" != "$root" ] || break
        dir=$(dirname -- "$dir")
    done

    if [ -n "$toolchain" ]; then args+=(+"$toolchain"); fi
    args+=(--edition "${edition:-2021}")
    if [ -n "$config_path" ]; then args+=(--config-path "$config_path"); fi
    tmp=$(mktemp) || return
    # Stdin keeps rustfmt from formatting child modules as a side effect.
    if (cd -- "$(dirname -- "$file")" && rustfmt "${args[@]}" < "$file" > "$tmp") &&
        ! cmp -s "$tmp" "$file"; then
        cat "$tmp" > "$file"
    fi
    rm -f -- "$tmp"
}

while IFS= read -r -d '' file; do
    format_file "$file"
done < <(jq -j '
    if .tool_name == "apply_patch" then
      (.tool_input.command // "" | split("\n") |
        map(select(test("^\\*\\*\\* (Add File|Update File|Move to): ")) |
          sub("^\\*\\*\\* (Add File|Update File|Move to): "; "")) | unique[])
    else
      .tool_input.file_path // empty
    end | ., "\u0000"
' <<<"$payload")

exit 0
