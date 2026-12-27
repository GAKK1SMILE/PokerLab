#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build.sh
installed="$HOME/Applications/PokerLab.app"
info="$installed/Contents/Info.plist"
if [[ -f "$info" ]] && cmp -s Packaging/Info.plist "$info" && [[ ! -L "$installed" ]]; then
    open "$installed"
else
    open "$PWD/dist/PokerLab.app"
fi
