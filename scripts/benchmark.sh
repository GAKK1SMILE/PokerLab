#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/swift-build.sh -c release --product ContentCheck
"$(swift build -c release --show-bin-path)/ContentCheck" --benchmark "$@"
