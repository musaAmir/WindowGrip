#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
swift build "$@" -c release
bin_dir="$(swift build "$@" -c release --show-bin-path)"
app_dir="${WINDOWGRIP_APP_DIR:-$PWD/build/WindowGrip.app}"

mkdir -p "$app_dir/Contents/MacOS"
install -m 755 "$bin_dir/WindowGrip" "$app_dir/Contents/MacOS/WindowGrip"
install -m 644 Info.plist "$app_dir/Contents/Info.plist"

# Compile the Icon Composer icon into Assets.car, plus an .icns for older macOS.
mkdir -p "$app_dir/Contents/Resources"
install -m 644 website/feedback/config.json "$app_dir/Contents/Resources/Feedback.json"
xcrun actool Icon/WindowGrip.icon --compile "$app_dir/Contents/Resources" \
    --platform macosx --minimum-deployment-target 14.0 --app-icon WindowGrip \
    --output-partial-info-plist "$PWD/.build/icon-info.plist" >/dev/null
# actool's .icns stops at 256 px; use the full-size one from Icon/export.sh.
install -m 644 Icon/WindowGrip.icns "$app_dir/Contents/Resources/WindowGrip.icns"

# Embed Sparkle (resolved by SwiftPM) for in-app updates.
sparkle_src="$PWD/.build/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework"
if [[ ! -d "$sparkle_src" ]]; then
    echo "Sparkle's binary artifact is missing. Run swift package resolve and try again." >&2
    exit 1
fi
sparkle="$app_dir/Contents/Frameworks/Sparkle.framework"
rm -rf "$sparkle"
mkdir -p "$app_dir/Contents/Frameworks"
ditto "$sparkle_src" "$sparkle"
# WindowGrip isn't sandboxed, so Sparkle's optional XPC services are never used.
rm -rf "$sparkle/Versions/B/XPCServices" "$sparkle/XPCServices"
install -m 644 .build/artifacts/sparkle/Sparkle/LICENSE "$app_dir/Contents/Resources/Sparkle-LICENSE"
# macOS ties Accessibility access to the app's signature. An Apple Development
# identity keeps that signature stable across rebuilds; ad hoc signing changes
# it every build. Set WINDOWGRIP_SIGN_IDENTITY to choose a specific identity.
identity="${WINDOWGRIP_SIGN_IDENTITY:-}"
if [[ -z "$identity" ]]; then
    identity="$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/Apple Development/ { print $2; exit }')"
fi
if [[ -n "$identity" ]]; then
    sign_args=(--force --options runtime --sign "$identity")
    # Notarization needs a secure timestamp; WINDOWGRIP_TIMESTAMP=1 adds one.
    [[ -n "${WINDOWGRIP_TIMESTAMP:-}" ]] && sign_args+=(--timestamp)
else
    sign_args=(--force --sign -)
fi
# Sign inside-out with one identity; the hardened runtime refuses a framework
# signed by a different team.
codesign "${sign_args[@]}" "$sparkle/Versions/B/Autoupdate"
codesign "${sign_args[@]}" "$sparkle/Versions/B/Updater.app"
codesign "${sign_args[@]}" "$sparkle"
codesign "${sign_args[@]}" "$app_dir"
codesign --verify --deep --strict "$app_dir"
if [[ -n "$identity" ]]; then
    echo "Signed with ${identity%%:*}" >&2
else
    echo "Signed ad hoc; Accessibility access will reset after each rebuild" >&2
fi
# Tell Launch Services about this build so Finder shows the current icon.
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$app_dir"
printf '%s\n' "$app_dir"
