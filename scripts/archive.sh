#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/verify-bundle.sh
work="$(mktemp -d "$PWD/.build/archive.XXXXXXXX")"
zipfile="$work/PokerLab-arm64.zip"
ditto -c -k --keepParent dist/PokerLab.app "$zipfile"
ditto -x -k "$zipfile" "$work"
codesign --verify --strict "$work/PokerLab.app"
diff -r dist/PokerLab.app "$work/PokerLab.app"
mv "$work/PokerLab.app" "$work/verified-bundle"
if [[ -f dist/PokerLab-arm64.zip ]]; then
    mv dist/PokerLab-arm64.zip "$work/previous.zip"
fi
mv "$zipfile" dist/
echo "压缩包已解压验证  $PWD/dist/PokerLab-arm64.zip"
