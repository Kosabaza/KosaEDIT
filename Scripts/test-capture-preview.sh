#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-capture-preview.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT

# Compile the production receivers without constructing SDK/camera controllers.
# Synthetic samples exercise their actual recording and preview handlers.
combined_source="$test_directory/CapturePreviewTests.swift"
cat Sources/KosaCore/CaptureRecordingOptions.swift Sources/KosaHardware/CapturePreview.swift Sources/KosaHardware/CaptureSamples.swift > "$combined_source"
sed '/^import KosaCore$/d' Sources/KosaHardware/CaptureRecording.swift >> "$combined_source"
sed -n '/^private final class CaptureReceiver:/,$p' Sources/KosaHardware/DeckLinkCapture.swift >> "$combined_source"
sed -n '/^private final class CameraFrameReceiver:/,$p' Sources/KosaHardware/AVFoundationCapture.swift >> "$combined_source"
cat Scripts/capture-preview-regression.swift >> "$combined_source"
swiftc -parse-as-library -swift-version 5 "$combined_source" -o "$test_directory/CapturePreviewTests"
"$test_directory/CapturePreviewTests" "$test_directory"
