#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build dist
scripts/swift-build.sh -c release --product PokerLab
bin="$(swift build -c release --show-bin-path)/PokerLab"
work="$(mktemp -d "$PWD/.build/package.XXXXXXXX")"
bundle="$work/PokerLab.app"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources/zh-Hans.lproj"
install -m 755 "$bin" "$bundle/Contents/MacOS/PokerLab"
cp Packaging/Info.plist "$bundle/Contents/Info.plist"
cp Packaging/PokerLab.icns PokerLab-Levels.json "$bundle/Contents/Resources/"
cp -R Sources/Content/Guides "$bundle/Contents/Resources/"
plutil -lint "$bundle/Contents/Info.plist"
codesign --force --sign - --timestamp=none "$bundle"
codesign --verify --strict --verbose=1 "$bundle"
cmp PokerLab-Levels.json "$bundle/Contents/Resources/PokerLab-Levels.json"
diff -r Sources/Content/Guides "$bundle/Contents/Resources/Guides"
if [[ -e dist/PokerLab.app ]]; then
    mv dist/PokerLab.app "$work/previous-bundle"
fi
mv "$bundle" dist/
echo "可运行应用  $PWD/dist/PokerLab.app"
# Keep an existing per-user installation up to date. A first install
# requires scripts/install.sh. A standalone archive build stays portable.
if [[ -d "$HOME/Applications/PokerLab.app" && "${1:-}" != "--package-only" ]]; then
    swift scripts/Install.swift --refresh
fi
