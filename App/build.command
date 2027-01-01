#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"

product=../奶蛙.app
if [[ "${1:-}" == "--stage" ]]; then
  mkdir -p .build
  product=.build/奶蛙.app
fi

# Build on the same volume so the finished app can be swapped in atomically.
work=$(mktemp -d .naiwa-build.XXXXXXXX)
trap 'rm -rf -- "$work"' EXIT
app="$work/奶蛙.app"
resources="$app/Contents/Resources"
mkdir -p "$work/Modules" "$app/Contents/MacOS" "$resources"
plutil -lint Info.plist
cp Info.plist "$app/Contents/"
cp Resources/Naiwa.icns "$resources/"
for take in Laugh Stance Bridges Typing Thinking Dance Salute Boxing; do
  mkdir -p "$resources/$take"
  cp Resources/"$take"/*.png "$resources/$take/"
done

xcrun swiftc -module-cache-path "$work/Modules" -target arm64-apple-macosx13.0 \
  -O Sources/*.swift -o "$app/Contents/MacOS/Naiwa"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
if [[ -e "$product" || -L "$product" ]]; then
  if [[ -L "$product" || "$(plutil -extract CFBundleIdentifier raw "$product/Contents/Info.plist")" != "$(plutil -extract CFBundleIdentifier raw Info.plist)" ]]; then
    echo "目标不是奶蛙应用，已保留原文件：$product" >&2
    exit 1
  fi
  codesign --verify --strict "$product"
fi
xcrun swift -module-cache-path "$work/Modules" Install.swift "$app" "$product"
codesign --verify --strict "$product"
echo "已生成 ${product:A}"
