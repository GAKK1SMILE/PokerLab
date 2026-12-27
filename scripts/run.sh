#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
status=0
./scripts/build.sh || status=$?
# 3 means the tested app is installed and the private push is pending.
if [[ "$status" != 0 && "$status" != 3 ]]; then exit "$status"; fi
installed="$HOME/Applications/PokerLab.app"
info="$installed/Contents/Info.plist"
if [[ -f "$info" ]] && cmp -s Packaging/Info.plist "$info" && [[ ! -L "$installed" ]]; then
    open "$installed"
else
    open "$PWD/dist/PokerLab.app"
fi
exit "$status"
