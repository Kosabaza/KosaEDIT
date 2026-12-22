#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
benchmark_directory=$(mktemp -d "${TMPDIR:-/tmp}/kosa-performance.XXXXXX")
trap 'rm -rf "$benchmark_directory"' EXIT
# Optimized CPU-only benchmark. A fresh immutable fixture is built for each size.
# Includes the real display cache without SwiftUI, hardware, or an app process.
python3 - "$benchmark_directory/PerformanceBenchmark.swift" <<'PYBENCH'
from pathlib import Path
import sys
paths = sorted(Path('Sources/KosaCore').glob('*.swift'))
paths += [Path('Sources/KosaEdit/ProjectPresentationCache.swift'), Path('Tests/KosaCoreTests/LegacyTimelineEngine.swift'), Path('Scripts/performance-benchmark.swift')]
Path(sys.argv[1]).write_text('\n'.join(path.read_text().replace('import KosaCore\n', '') for path in paths))
PYBENCH
swiftc -O -parse-as-library -swift-version 5 "$benchmark_directory/PerformanceBenchmark.swift" \
  -o "$benchmark_directory/PerformanceBenchmark"
"$benchmark_directory/PerformanceBenchmark"
