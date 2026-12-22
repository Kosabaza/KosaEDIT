#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
waveform_benchmark_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-waveform-benchmark.XXXXXX")
trap 'rm -rf "$waveform_benchmark_directory"' EXIT
swiftc -parse-as-library -swift-version 5 -O Sources/KosaEdit/ReferenceWaveformLoader.swift \
  Scripts/waveform-performance.swift -o "$waveform_benchmark_directory/WaveformBenchmark"
"$waveform_benchmark_directory/WaveformBenchmark" "$@"
