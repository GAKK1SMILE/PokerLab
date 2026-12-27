#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
n="${1:-1000}"
if [[ ! "$n" =~ ^[1-9][0-9]*$ ]]; then echo "请提供正整数种子数" >&2; exit 2; fi
scripts/swift-build.sh -c release --product ContentCheck
bin="$(swift build -c release --show-bin-path)/ContentCheck"
mkdir -p .build/stress
pids=()
# Each process is isolated and reads the catalog packaged by SwiftPM.
for a in 1 3 5 7; do
    "$bin" "$n" "M$a" "M$((a+1))" > ".build/stress/group-$a.log" 2>&1 &
    pids+=("$!")
done
status=0
for pid in "${pids[@]}"; do wait "$pid" || status=1; done
for f in .build/stress/group-*.log; do
    grep -E '✕|内容检查' "$f" || status=1
done
exit "$status"
