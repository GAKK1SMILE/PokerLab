#!/bin/bash
# Interactive QA runs never write an attempt to the learner's real database.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/swift-build.sh --product PokerLab
qa="$PWD/.build/QA/PokerLab QA.app"
mkdir -p "$qa/Contents/MacOS" "$qa/Contents/Resources"
cp "$(swift build --show-bin-path)/PokerLab" "$qa/Contents/MacOS/PokerLab"
cp Packaging/Info.plist "$qa/Contents/Info.plist"
cp Packaging/PokerLab.icns PokerLab-Levels.json "$qa/Contents/Resources/"
cp -R Sources/Content/Guides "$qa/Contents/Resources/"
plutil -replace CFBundleIdentifier -string local.pokerlab.testwindow "$qa/Contents/Info.plist"
plutil -replace CFBundleDisplayName -string "PokerLab QA" "$qa/Contents/Info.plist"
plutil -replace CFBundleName -string "PokerLab QA" "$qa/Contents/Info.plist"
codesign -f -s - --timestamp=none "$qa"
open -g "$qa" --args --inspect-ui
