#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
KOSA_TIMELINE_MOUSE_PROBE=1 zsh Scripts/test-user-interface.sh "$@"
