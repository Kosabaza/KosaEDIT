#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
test_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-waveform.XXXXXX")
trap 'rm -rf "$test_directory"' EXIT
# Real AVAudioFile fixtures; no GUI, audio device, playback, or network access.
swiftc -parse-as-library -swift-version 5 Sources/KosaEdit/ReferenceWaveformLoader.swift \
  Scripts/waveform-regression.swift -o "$test_directory/WaveformTests"
"$test_directory/WaveformTests"
