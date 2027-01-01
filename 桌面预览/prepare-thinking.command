#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
mkdir -p .build/Modules
xcrun swiftc -module-cache-path .build/Modules -target arm64-apple-macosx13.0 -O \
    Take.swift Character.swift Registration.swift PrepareThinking.swift -o .build/prepare-thinking
.build/prepare-thinking
