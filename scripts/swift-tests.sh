#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ $(xcode-select -p) == */CommandLineTools && -z "${DEVELOPER_DIR:-}" ]]; then
  swift test --enable-swift-testing --disable-xctest -Xswiftc "-F$(xcode-select -p)/Library/Developer/Frameworks" "$@"
else
  swift test "$@"
fi
