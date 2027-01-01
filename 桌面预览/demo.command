#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
mkdir -p .build/Modules
xcrun swiftc -module-cache-path .build/Modules -target arm64-apple-macosx13.0 \
    Artwork.swift Take.swift Motion.swift Character.swift Demo.swift -o .build/demo
.build/demo "$@"
