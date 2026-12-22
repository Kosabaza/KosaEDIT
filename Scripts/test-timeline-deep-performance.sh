#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
mode="${1:?Use --prepare, before or after}"
test_directory="${2:?Provide a dedicated test directory}"
if [[ "$mode" == "--prepare" ]]; then
  python3 Scripts/prepare-timeline-deep-performance.py "$test_directory"
  exit 0
fi
[[ "$mode" == "before" || "$mode" == "after" ]]
swiftc -parse-as-library -O -swift-version 5 -module-cache-path "$test_directory/$mode-ModuleCache" \
  "$test_directory/$mode.swift" -o "$test_directory/$mode.app/Contents/MacOS/TimelineDeepTests"
if [[ "${3:-}" == "--compile-only" ]]; then exit 0; fi
KOSA_TIMELINE_DEEP_MODE="$mode" "$test_directory/$mode.app/Contents/MacOS/TimelineDeepTests"
