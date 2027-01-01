#!/bin/zsh
set -euo pipefail
input="${1:A}"
cd "${0:A:h}"
mkdir -p .build/Modules
xcrun swiftc -module-cache-path .build/Modules -target arm64-apple-macosx13.0 -O Take.swift Prepare.swift -o .build/prepare
.build/prepare "$input" Laugh
