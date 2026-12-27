#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
case "$*" in
    --package-only) exec ./scripts/package.sh ;;
    --install|"") ;;
    *) echo "用法  ./scripts/build.sh [--package-only | --install]" >&2; exit 1 ;;
esac

# Local opt-in. A downloaded source archive or a new clone never pushes.
if [[ -e .git && "$(git config --local --bool --get pokerlab.autoSync 2>/dev/null || true)" == true ]]; then
    exec python3 scripts/update.py "$@"
fi
./scripts/package.sh
if [[ "$*" == "--install" ]]; then
    swift scripts/Install.swift
elif [[ -d "$HOME/Applications/PokerLab.app" ]]; then
    swift scripts/Install.swift --refresh
fi
