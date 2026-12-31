#!/bin/bash
set -euo pipefail
source "$(dirname "$0")/bootstrap.sh"
fixtures=.build/speech
mkdir -p "$fixtures"
# 系统本地合成的固定测试语句，不打开麦克风。
say -v Tingting -o "$fixtures/zh.aiff" '今天天气很好，我们一起去公园散步。'
say -v Samantha -o "$fixtures/en.aiff" 'Good morning. This is a test of local voice input.'
for lang in zh en; do
    afconvert -f WAVE -d LEF32@16000 -c 1 "$fixtures/$lang.aiff" "$fixtures/$lang.wav"
done
swift test --disable-automatic-resolution "$@"
