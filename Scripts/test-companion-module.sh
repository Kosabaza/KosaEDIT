#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
module_directory="$PWD/Integrations/Companion/companion-module-kosaedit-control"
if [[ -n "${KOSA_COMPANION_NODE:-}" ]]; then
  companion_node="$KOSA_COMPANION_NODE"
elif command -v node >/dev/null 2>&1; then
  companion_node=$(command -v node)
elif [[ -x tmp/companion-runtime/node-v22.23.3-darwin-arm64/bin/node ]]; then
  companion_node="$PWD/tmp/companion-runtime/node-v22.23.3-darwin-arm64/bin/node"
else
  print -u2 "Node.js is required for Companion module tests; set KOSA_COMPANION_NODE."
  exit 1
fi
if [[ ! -d "$module_directory/node_modules/@companion-module/base" ]]; then
  print -u2 "Install local module dependencies with pnpm install in $module_directory first."
  exit 1
fi
"$companion_node" --test "$module_directory"/test/*.test.js
if [[ -f "$module_directory/pkg/main.js" ]]; then
  KOSA_MODULE_ENTRYPOINT="$module_directory/pkg/main.js" KOSA_MODULE_MANIFEST="$module_directory/pkg/companion/manifest.json" "$companion_node" --test "$module_directory/test/ipc.test.js"
fi
cd "$module_directory"
"$companion_node" node_modules/@companion-module/tools/scripts/check.js
