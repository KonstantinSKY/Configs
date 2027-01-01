#!/usr/bin/env bash
set -euo pipefail
umask 077

binary=$1
models=$2
store=${STORE:-"$HOME/Development/.rust-code-mcp"}
revision=dfa9486e4d558cff7739658f645ae4c0f9d37e46
model=models--Qdrant--bge-small-en-v1.5-onnx-Q
model_revision=aa8f8b060edb00e03bfdd08813a2949946c8ba55

printf '%s  %s\n' 7c6200da26dfd7b88813ad25581b145aae4920f993891dbb94a076da73a576d4 "$binary" | sha256sum -c -
(
    cd -- "$models/$model/snapshots/$model_revision"
    sha256sum -c <<'HASHES'
13582bcf2effc85b7bf3d3f5532e686bc1c9ce86bb009d10f0ec33cbe92299dd  config.json
51f1bd0addd6e859e42c2c8021a5e5461385bb676a649f4b269aa445449f2431  model_optimized.onnx
5d5b662e421ea9fac075174bb0688ee0d9431699900b90662acd44b2a350503a  special_tokens_map.json
d241a60d5e8f04cc1b2b3e9ef7a4921b27bf526d9f6050ab90f9267a1f9e5c66  tokenizer.json
0b29c7bfc889e53b36d9dd3e686dd4300f6525110eaa98c76a5dafceb2029f53  tokenizer_config.json
HASHES
)
mkdir -p -- "$store"/{bin,models,empty,aixdev/{data,state,cargo/registry,home/.cache/huggingface/hub}}
exec 8>"$store/.install.lock"
flock 8

install_new() {
    local source=$1 target=$2 mode=$3 staged
    [[ ! -e "$target" ]] || return 0
    staged=$(mktemp "${target%/*}/.rust-code-mcp.XXXXXX")
    if ! install -m "$mode" -- "$source" "$staged"; then
        rm -f -- "$staged"
        return 1
    fi
    mv -T -- "$staged" "$target"
}

destination="$store/bin/rust-code-mcp-$revision"
install_new "$binary" "$destination" 0700
printf '%s  %s\n' 7c6200da26dfd7b88813ad25581b145aae4920f993891dbb94a076da73a576d4 "$destination" | sha256sum -c -
cache="$store/models/$model"
mkdir -p -- "$cache/refs" "$cache/snapshots/$model_revision"
for name in config.json model_optimized.onnx special_tokens_map.json tokenizer.json tokenizer_config.json; do
    source="$models/$model/snapshots/$model_revision/$name"
    target="$cache/snapshots/$model_revision/$name"
    install_new "$source" "$target" 0600
    cmp -- "$source" "$target"
done
if [[ ! -e "$cache/refs/main" ]]; then
    printf '%s' "$model_revision" > "$cache/refs/main"
fi
[[ $(<"$cache/refs/main") == "$model_revision" ]]
