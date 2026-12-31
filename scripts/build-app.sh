#!/bin/bash
set -euo pipefail
source "$(dirname "$0")/bootstrap.sh"
swift build -c release --disable-automatic-resolution
product=$(swift build -c release --show-bin-path)/TinyType
mkdir -p build
stage=$(mktemp -d build/pack.XXXXXX)
trap 'rm -rf "$stage"' EXIT
app="$stage/TinyType.app"
resources="$app/Contents/Resources"
mkdir -p "$app/Contents/MacOS" "$resources/Models"
install -m 755 "$product" "$app/Contents/MacOS/TinyType"
cp Resources/Info.plist "$app/Contents/"
if [[ -n "${TINYTYPE_BUNDLE_ID:-}" ]]; then
    plutil -replace CFBundleIdentifier -string "$TINYTYPE_BUNDLE_ID" "$app/Contents/Info.plist"
fi
cp Resources/TinyType.icns Resources/*.txt Resources/Models.sha256 "$resources/"
cp Vendor/tinyasr/LICENSE "$resources/TinyASR-LICENSE.txt"
while read -r hash path; do cp "$path" "$resources/Models/"; done <Resources/Models.sha256
plutil -lint "$app/Contents/Info.plist"
(cd "$resources" && shasum -a 256 -c Models.sha256)
codesign --force --sign - --timestamp=none "$app"
codesign --verify --strict --verbose=2 "$app"
if [[ -d build/TinyType.app ]]; then mv build/TinyType.app "$stage/previous.app"; fi
mv "$app" build/TinyType.app
echo "已生成 $(pwd)/build/TinyType.app"
