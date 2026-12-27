#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="dist/PokerLab.app"
plutil -lint "$app/Contents/Info.plist"
codesign --verify --strict --verbose=2 "$app"
cmp PokerLab-Levels.json "$app/Contents/Resources/PokerLab-Levels.json"
diff -r Sources/Content/Guides "$app/Contents/Resources/Guides"
file "$app/Contents/MacOS/PokerLab"
test -s "$app/Contents/Resources/PokerLab.icns"
echo '已对照应用二进制、签名、课程清单及各专题讲解。'
