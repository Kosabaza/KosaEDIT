#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
audio_devices_test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-audio-output-devices.XXXXXX")
trap 'rm -rf "$audio_devices_test_directory"' EXIT
# The production enumerator only reads CoreAudio properties. This executable
# never creates a stream, starts an audio device or changes the default route.
swiftc -parse-as-library -swift-version 5 \
  Sources/KosaHardware/AudioOutputDevices.swift Scripts/audio-output-devices-regression.swift \
  -o "$audio_devices_test_directory/AudioOutputDevicesTests"
"$audio_devices_test_directory/AudioOutputDevicesTests"
