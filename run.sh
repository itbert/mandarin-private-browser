#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
mkdir -p .build
browser_binary=".build/Mandarin Browser"
# Swift's compiled modules store the absolute cache path.
cache_key="$(printf '%s' "$PWD" | shasum -a 256)"
module_cache="$PWD/.build/module-cache-${cache_key%% *}"
swiftc -module-cache-path "$module_cache" browser.swift file-picker.swift hotkeys.swift -o "$browser_binary" -framework Cocoa -framework WebKit -framework Carbon
printf '%s\n' 'Environment ready. The mandarins are in sync.'
if [[ ${1:-} == --no-hotkeys ]]; then
  shift
  exec "$browser_binary" "$@"
fi
exec "$browser_binary" --hotkey-host "$@"
