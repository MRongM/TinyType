#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

revision=0b8ad96c026b90e3d47e20fa2b3d7b0c87a68239
cache=.build/downloads
mkdir -p Models "$cache"
tmp=$(mktemp -d "$cache/temp.XXXXXX")
trap 'rm -rf "$tmp"' EXIT

check() {
    [[ -f "$2" && "$(shasum -a 256 "$2" | cut -d ' ' -f 1)" == "$1" ]]
}
fetch() {
    local name="$1" digest="$2" compressed="$cache/$1.gz"
    if ! check "$digest" "$compressed"; then
        echo "下载并校验 $name"
        curl -q --fail --silent --show-error --location --proxy http://127.0.0.1:7890 --noproxy '' \
            --proto '=https' --proto-redir '=https' --connect-timeout 25 --max-time 360 --retry 2 --retry-all-errors \
            "https://huggingface.co/TelegramMessenger/TinyASR/resolve/$revision/models/$name.gz" \
            --output "$tmp/$name.gz"
        check "$digest" "$tmp/$name.gz" || { echo "$name 校验失败" >&2; return 1; }
        mv "$tmp/$name.gz" "$compressed"
    fi
    gzip -dc "$compressed" > "$tmp/$name"
    mv "$tmp/$name" "Models/$name"
    echo "已就绪 $name"
}
fetch zh.tzf 533cd1ccf30fc6f4e0308dfa81f80f0323bacc51a927c1850a24e7a8e176bb59
fetch silero_vad.onnx 4f4fd094f7d05a852d037c5c190c91fd2c0b87047f4f788da63ad7322e7fbc13
fetch tinypar.tpar cc84c450dd4e4fd84932e09f1e4154cced22ce2026a2e949d26ceeca072a4d50
fetch en-ru-uk.tzf 5215d4e6c90b9c119f1267862d83833ba5b6ea9c28c5df4ebefe4265e26f2f53
fetch tinylid.bin 40237963d6012b31ac8a62a3efe887f0a1a1a07ed6dd99bf0b3e48b739029876
