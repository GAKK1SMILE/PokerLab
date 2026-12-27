#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/swift-tests.sh -c release
if command -v node >/dev/null 2>&1; then
    node verify.cjs
fi
bin="$(swift build -c release --show-bin-path)/ContentCheck"
if [[ ! -x "$bin" ]]; then swift build -c release --product ContentCheck; fi
if [[ "${1:-}" == "--no-report" ]]; then
    "$bin"
else
    "$bin" --report
fi
./scripts/verify-project.sh
