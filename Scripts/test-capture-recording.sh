#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-capture-recording.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
combined_source="$test_directory/CaptureRecordingTests.swift"
cat Sources/KosaCore/CaptureRecordingOptions.swift Sources/KosaHardware/CaptureSamples.swift > "$combined_source"
sed '/^import KosaCore$/d' Sources/KosaHardware/CaptureRecording.swift >> "$combined_source"
cat Scripts/capture-recording-regression.swift >> "$combined_source"
swiftc -parse-as-library -swift-version 5 "$combined_source" -o "$test_directory/CaptureRecordingTests"
"$test_directory/CaptureRecordingTests" "$test_directory"
