#!/bin/bash
# Regenerates the PNG exports and the full-size .icns from WindowGrip.icon.
# Needs Xcode's Icon Composer. Run after editing the icon.
set -euo pipefail
cd "$(dirname "$0")"
ictool="$(xcode-select -p)/../Applications/Icon Composer.app/Contents/Executables/ictool"
render() { "$ictool" WindowGrip.icon --export-image --output-file "$1" --platform macOS \
    --rendition "$2" --width "$3" --height "$3" --scale 1 --design-generation 27 >/dev/null; }

for rendition in Default Dark; do render "WindowGrip-$rendition-1024.png" "$rendition" 1024; done

iconset="$(mktemp -d)/WindowGrip.iconset"
mkdir -p "$iconset"
for size in 16 32 128 256 512; do
    render "$iconset/icon_${size}x${size}.png" Default "$size"
    render "$iconset/icon_${size}x${size}@2x.png" Default "$((size * 2))"
done
iconutil -c icns "$iconset" -o WindowGrip.icns
rm -rf "$(dirname "$iconset")"
echo "Wrote WindowGrip.icns and PNG exports"
