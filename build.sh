#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

minimum="$(plutil -extract LSMinimumSystemVersion raw Info.plist)"
case "${1:-}" in
    "") out=".build"; archs=("$(uname -m)") ;;
    --universal) out=".build/universal"; archs=(arm64 x86_64) ;;
    *) echo "Usage: ./build.sh [--universal]" >&2; exit 2 ;;
esac

app="$out/PomoVim.app"
mkdir -p .build/cache "$out/Art.iconset" "$app/Contents/"{MacOS,Resources}
swiftc -module-cache-path .build/cache -parse-as-library Tools/Artwork.swift Tools/MiniArtwork.swift -o "$out/art"
"$out/art" "$app/Contents/Resources" "$out/Art.iconset"
cp Info.plist "$app/Contents/"

# Pass the target explicitly. Swift can otherwise use the build machine's OS.
slices=()
for arch in "${archs[@]}"; do
    binary="$out/PomoVim-$arch"
    swiftc -module-cache-path .build/cache -target "$arch-apple-macosx$minimum" \
        -parse-as-library -O -whole-module-optimization Sources/*.swift -o "$binary"
    slices+=("$binary")
done
if [[ ${#slices[@]} -eq 1 ]]; then
    cp "${slices[0]}" "$app/Contents/MacOS/PomoVim"
else
    lipo -create "${slices[@]}" -output "$app/Contents/MacOS/PomoVim"
fi
codesign --force --sign - "$app"
codesign --verify --strict --all-architectures "$app"
printf 'Built %s/%s\n' "$PWD" "$app"
