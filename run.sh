#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
mkdir -p .build
browser_binary=".build/Mandarin Browser"
swiftc -module-cache-path .build/module-cache browser.swift file-picker.swift hotkeys.swift -o "$browser_binary" -framework Cocoa -framework WebKit -framework Carbon
if [[ ${1:-} == --no-hotkeys ]]; then
  shift
  exec "$browser_binary" "$@"
fi
exec "$browser_binary" --hotkey-host "$@"
