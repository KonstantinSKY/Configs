#!/usr/bin/env bash
set -euo pipefail

version=0.51.4
target="${HOME}/.local/bin/ast-grep"
skill=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/skill/ast-grep" && pwd -P)
gemini_skill="${HOME}/.gemini/skills/ast-grep"

link_gemini_skill() {
    if [[ -L "$gemini_skill" ]] && [[ "$(readlink -f -- "$gemini_skill")" == "$skill" ]]; then
        return
    fi
    if [[ -e "$gemini_skill" || -L "$gemini_skill" ]]; then
        printf 'Existing Gemini skill kept: %s\n' "$gemini_skill"
        return
    fi
    mkdir -p -- "${gemini_skill%/*}"
    ln -sT -- "$skill" "$gemini_skill"
    printf 'Linked Gemini CLI skill: %s\n' "$gemini_skill"
}

if [[ -x "$target" ]] && [[ "$("$target" --version)" == "ast-grep $version" ]]; then
    printf 'Already installed: %s (ast-grep %s)\n' "$target" "$version"
    link_gemini_skill
    exit 0
fi
if [[ -e "$target" || -L "$target" ]]; then
    printf 'Existing installation needs manual review: %s\n' "$target" >&2
    exit 1
fi

case "$(uname -s):$(uname -m)" in
    Linux:x86_64)
        platform=x86_64-unknown-linux-gnu
        digest=d45e3e09868fe7feda84a8d3ea507529c651b5a251e4a39b628a4030180b02e1
        ;;
    Linux:aarch64)
        platform=aarch64-unknown-linux-gnu
        digest=f69f77886e2facaf1ef953566f2dc50cbdc8a6ee0f491d77bbb213443fc7113b
        ;;
    *)
        printf 'This installer supports Linux x86_64 and aarch64 with glibc.\n' >&2
        exit 1
        ;;
esac

mkdir -p -- "${target%/*}"
stage=$(mktemp -d "${target%/*}/.ast-grep.XXXXXXXX")
trap 'rm -f -- "$stage/ast-grep" "$stage/release.zip"; rmdir -- "$stage"' EXIT

archive="${AST_GREP_ARCHIVE:-$stage/release.zip}"
if [[ -z "${AST_GREP_ARCHIVE:-}" ]]; then
    url="https://github.com/ast-grep/ast-grep/releases/download/$version/app-$platform.zip"
    curl --fail --silent --show-error --location --retry 2 --max-time 120 "$url" -o "$archive"
fi
actual=$(sha256sum < "$archive")
if [[ "${actual%% *}" != "$digest" ]]; then
    printf 'SHA-256 mismatch for AST-grep %s (%s).\n' "$version" "$platform" >&2
    exit 1
fi

unzip -p "$archive" ast-grep > "$stage/ast-grep"
chmod 0755 "$stage/ast-grep"
[[ "$("$stage/ast-grep" --version)" == "ast-grep $version" ]]
ln -T -- "$stage/ast-grep" "$target"
printf 'Installed: %s (ast-grep %s)\n' "$target" "$version"
link_gemini_skill
