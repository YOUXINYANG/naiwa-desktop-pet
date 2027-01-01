#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
app=../奶蛙.app
if [[ "${1:-}" == "--stage" ]]; then app=.build/奶蛙.app; fi
app=${app:A}
codesign --verify --strict "$app"
cmp Info.plist "$app/Contents/Info.plist"
diff -qr -x .DS_Store Resources "$app/Contents/Resources"

# Keep test screenshots and compiler output out of the project.
work=$(mktemp -d "${TMPDIR:-/tmp}/naiwa-test.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work/.build/Modules"
xcrun swiftc -module-cache-path "$work/.build/Modules" -target arm64-apple-macosx13.0 \
  Sources/{Expression,Take,Motion,Character,Preview}.swift Tests/Check.swift -o "$work/check"
(cd "$work" && ./check "$app")
