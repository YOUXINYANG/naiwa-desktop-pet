#!/bin/zsh
# Offline import of the 01 GIF. The desktop app only needs the resulting PNGs.
set -euo pipefail
cd "${0:A:h}"
mkdir -p .build/Modules
flags=(-module-cache-path .build/Modules -target arm64-apple-macosx14.0 -O)
input="../动作选片/奶蛙Hub五个动作/原动图/01-敬礼摇摆.gif"
work="$PWD/.build/salute-source"
mkdir -p "$work"
xcrun swiftc "$flags[@]" Segment.swift -o "$work/segment"
xcrun swiftc "$flags[@]" Take.swift Character.swift Registration.swift PrepareSalute.swift -o .build/prepare-salute
"${FFMPEG:-ffmpeg}" -v error -y -i "$input" -fps_mode passthrough -pix_fmt rgb24 -f rawvideo "$work/prep.rgb"
# Keep masks cached only for the exact source exposures used to generate them.
if [[ ! -f "$work/segmented.rgb" ]] || ! cmp -s "$work/prep.rgb" "$work/segmented.rgb"; then
    if [[ -d "$work/masks" ]]; then mv "$work/masks" "$work/masks-$(uuidgen)"; fi
fi
(cd "$work" && ./segment 320 320 40)
cp "$work/prep.rgb" "$work/segmented.rgb"
.build/prepare-salute "$work"
