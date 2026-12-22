#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

case "${1:-}" in
    ""|--with-pkg) ;;
    *) echo "Usage: ./package.sh [--with-pkg]" >&2; exit 2 ;;
esac

./build.sh --universal
app=".build/universal/PomoVim.app"
binary="$app/Contents/MacOS/PomoVim"
version="$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
identifier="$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")"
minimum="$(plutil -extract LSMinimumSystemVersion raw "$app/Contents/Info.plist")"
base="PomoVim-$version"
lipo "$binary" -verify_arch arm64 x86_64
for arch in arm64 x86_64; do
    xcrun vtool -arch "$arch" -show-build "$binary" | grep -F "minos $minimum"
done

work="$(mktemp -d "$PWD/.build/package.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/disk/.background" dist
ditto "$app" "$work/disk/PomoVim.app"
ln -s /Applications "$work/disk/Applications"

# Give the volume its own icon and a Retina background at Finder point size.
cp "$app/Contents/Resources/AppIcon.icns" "$work/disk/.VolumeIcon.icns"
xcrun SetFile -a C "$work/disk"
swiftc -module-cache-path .build/cache Tools/InstallerArtwork.swift -o "$work/art"
"$work/art" "$app/Contents/Resources" "$work"
tiffutil -cathidpicheck "$work/scene-1x.tiff" "$work/scene-2x.tiff" -out "$work/disk/.background/scene.tiff"

# Reserve a Finder store before assigning HFS+ catalog IDs, without mounting a disk.
mkfile 8196 "$work/disk/.DS_Store"
hdiutil makehybrid -hfs -hfs-volume-name "PomoVim" -hfs-openfolder "$work/disk" \
    -o "$work/source.dmg" "$work/disk"
python3 -B Tools/InstallerLayout.py "$work/source.dmg" "$work/disk"
hdiutil convert "$work/source.dmg" -format UDZO -o "$work/$base.dmg" -quiet
hdiutil verify "$work/$base.dmg"
hdiutil convert "$work/$base.dmg" -format UDTO -o "$work/check" -quiet
cmp "$work/source.dmg" "$work/check.cdr"

mv "$work/$base.dmg" dist/
printf 'Built %s/dist/%s.dmg\n' "$PWD" "$base"

if [[ "${1:-}" != --with-pkg ]]; then exit 0; fi
base="$base-Universal"
mkdir -p "$work/root"
ditto "$app" "$work/root/PomoVim.app"
# The package has no installer scripts. Only put the app in /Applications.
pkgbuild --analyze --root "$work/root" "$work/components.plist"
plutil -replace 0.BundleIsRelocatable -bool false "$work/components.plist"
pkgbuild --root "$work/root" --component-plist "$work/components.plist" \
    --identifier "$identifier" --version "$version" --install-location /Applications "$work/PomoVim.pkg"
cat > "$work/Distribution.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="2">
  <title>PomoVim $version</title>
  <welcome file="Welcome.html"/>
  <conclusion file="Conclusion.html"/>
  <options customize="never" require-scripts="false" hostArchitectures="arm64,x86_64"/>
  <domains enable_anywhere="false" enable_currentUserHome="false" enable_localSystem="true"/>
  <volume-check>
    <allowed-os-versions><os-version min="$minimum"/></allowed-os-versions>
  </volume-check>
  <choices-outline><line choice="app"/></choices-outline>
  <choice id="app" visible="false" title="PomoVim"><pkg-ref id="$identifier"/></choice>
  <pkg-ref id="$identifier" version="$version" onConclusion="none">PomoVim.pkg</pkg-ref>
</installer-gui-script>
XML
productbuild --distribution "$work/Distribution.xml" --resources Packaging --package-path "$work" "$work/$base.pkg"
pkgutil --expand-full "$work/$base.pkg" "$work/check-pkg"
payload="$work/check-pkg/PomoVim.pkg/Payload/PomoVim.app"
diff -qr "$app" "$payload"
codesign --verify --strict --all-architectures "$payload"
mv "$work/$base.pkg" dist/
printf 'Built %s/dist/%s.pkg\n' "$PWD" "$base"
