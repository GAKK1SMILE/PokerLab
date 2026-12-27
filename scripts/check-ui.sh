#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/swift-build.sh --product PokerLab
OUT="$PWD/.build/inspection"
mkdir -p "$OUT"
POKERLAB_INSPECTION="$OUT" "$(swift build --show-bin-path)/PokerLab" --inspect-ui | tee "$OUT/render.log"
grep -q 'UI CHECK COMPLETE' "$OUT/render.log"
