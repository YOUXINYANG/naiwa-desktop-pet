#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
app=../奶蛙.app
if [[ "${1:-}" == "--stage" ]]; then app=.build/奶蛙.app; fi
codesign --verify --strict "$app"
for take in Laugh Stance Bridges Typing Thinking Dance Salute Boxing; do
  diff -qr "$take" "$app/Contents/Resources/$take"
done
xcrun swiftc -module-cache-path .build/Modules -target arm64-apple-macosx13.0 \
    Artwork.swift Take.swift Motion.swift Character.swift Preview.swift Check.swift -o .build/check
.build/check "$app"
