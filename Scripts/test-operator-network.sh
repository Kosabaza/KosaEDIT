#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
if [[ -n "${KOSA_COMPANION_NODE:-}" ]]; then
  operator_node="$KOSA_COMPANION_NODE"
elif command -v node >/dev/null 2>&1; then
  operator_node=$(command -v node)
elif [[ -x tmp/companion-runtime/node-v22.23.3-darwin-arm64/bin/node ]]; then
  operator_node="$PWD/tmp/companion-runtime/node-v22.23.3-darwin-arm64/bin/node"
else
  print -u2 "Node.js is required for operator page tests; set KOSA_COMPANION_NODE."
  exit 1
fi
"$operator_node" Scripts/operator-network-regression.js
