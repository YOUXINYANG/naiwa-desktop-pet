#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
app=".build/奶蛙.app"
resources="$app/Contents/Resources"
flags=(-module-cache-path .build/Modules -target arm64-apple-macosx13.0)
mkdir -p .build/{Modules,Naiwa.iconset} "$resources" "$app/Contents/MacOS"
plutil -lint Info.plist
cp Info.plist "$app/Contents/Info.plist"
for take in Laugh Stance Bridges Typing Thinking Dance Salute Boxing; do
  mkdir -p "$resources/$take"
  cp "$take"/*.png "$resources/$take/"
done
icon=../奶蛙.app/Contents/Resources/Naiwa.icns
if [[ -f "$resources/Naiwa.icns" && "$resources/Naiwa.icns" -nt Artwork.swift && "$resources/Naiwa.icns" -nt Icon.swift && "$resources/Naiwa.icns" -nt ../形象对照.png ]]; then
  : # Reuse the staged icon if a previous build already produced it.
elif [[ -f "$icon" && "$icon" -nt Artwork.swift && "$icon" -nt Icon.swift && "$icon" -nt ../形象对照.png ]]; then
  cp "$icon" "$resources/Naiwa.icns"
else
  xcrun swiftc "$flags[@]" Artwork.swift Icon.swift -o .build/icon
  .build/icon ../形象对照.png .build/Naiwa.iconset
  iconutil -c icns .build/Naiwa.iconset -o "$resources/Naiwa.icns"
fi
xcrun swiftc "$flags[@]" -O Artwork.swift Take.swift Motion.swift Character.swift Preview.swift main.swift -o .build/Naiwa
cp .build/Naiwa "$app/Contents/MacOS/Naiwa"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
if [[ "${1:-}" != "--stage" ]]; then
  xcrun swift -module-cache-path .build/Modules Install.swift
  app="../奶蛙.app"
  codesign --verify --strict "$app"
fi
echo "已生成 ${app:A}"
