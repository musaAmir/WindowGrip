#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
swift build "$@" -c release
bin_dir="$(swift build "$@" -c release --show-bin-path)"
app_dir="$PWD/build/EdgeGlide.app"

mkdir -p "$app_dir/Contents/MacOS"
install -m 755 "$bin_dir/EdgeGlide" "$app_dir/Contents/MacOS/EdgeGlide"
install -m 644 Info.plist "$app_dir/Contents/Info.plist"
codesign --force --sign - "$app_dir"
printf '%s\n' "$app_dir"
