#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
plutil -lint PokerLab.xcodeproj/project.pbxproj Packaging/Info.plist
/usr/bin/xmllint --noout --nonet PokerLab.xcodeproj/xcshareddata/xcschemes/PokerLab.xcscheme
swift package dump-package > /dev/null
if [[ -x "$(xcode-select -p)/usr/bin/xcodebuild" ]]; then
  xcodebuild -project PokerLab.xcodeproj -scheme PokerLab -configuration Release -derivedDataPath "$PWD/.build/Xcode" build
else
  echo '未检测到完整 Xcode。已核对项目清单与共享 Scheme 语法，跳过 xcodebuild。'
fi
