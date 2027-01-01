#!/bin/zsh
# Optional offline import for the supplied 1920x1080, 30 fps video.
set -euo pipefail
cd "${0:A:h}"
source_file="../动作选片/叶问起手式/经典战斗姿势-静音原片.mp4"
ffmpeg_bin="${FFMPEG:-ffmpeg}"
work="$(mktemp -d "${TMPDIR:-/tmp}/naiwa-stance.XXXXXXXX")"
trap 'rm -rf -- "$work"' EXIT
mkdir -p .build/Modules
flags=(-module-cache-path .build/Modules -target arm64-apple-macosx14.0 -O)
xcrun swiftc "$flags[@]" Segment.swift -o "$work/segment"
xcrun swiftc "$flags[@]" Take.swift StanceFrames.swift -o "$work/frames"
"$ffmpeg_bin" -v error -i "$source_file" -map 0:v:0 -an \
  -vf "crop=1240:1080:300:0,scale=620:540:flags=lanczos" \
  -pix_fmt rgb24 -f rawvideo "$work/prep.rgb"
root="$PWD"
cd "$work"
./segment
./frames "$work/rendered"
mkdir -p "$root/Stance"
cp rendered/*.png "$root/Stance/"
