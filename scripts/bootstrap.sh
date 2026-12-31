#!/bin/bash
# 由构建和测试脚本加载。只影响当前命令，不修改系统的开发工具选择。
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app/Contents/Developer ]]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
export MACOSX_DEPLOYMENT_TARGET=14.0
if ! shasum -a 256 -c Resources/Models.sha256 --quiet 2>/dev/null; then
    ./scripts/fetch-models.sh
    shasum -a 256 -c Resources/Models.sha256
fi
cargo "+${TINYTYPE_RUST_TOOLCHAIN:-1.95.0}" build --manifest-path Vendor/tinyasr/Cargo.toml \
    --target-dir .build/native --release --features c-api --locked --offline
