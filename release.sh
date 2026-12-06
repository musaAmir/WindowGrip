#!/bin/bash
# Builds a universal, Developer ID–signed, notarized WindowGrip.dmg for
# distribution outside the Mac App Store.
#
# One-time setup (see README > Releasing):
#   1. A "Developer ID Application" certificate in your keychain.
#   2. Notary credentials: xcrun notarytool store-credentials <profile-name>
#
# Usage:
#   WINDOWGRIP_RELEASE_IDENTITY="Developer ID Application: Name (TEAMID)" \
#   WINDOWGRIP_NOTARY_PROFILE=<profile-name> ./release.sh
#
# Set WINDOWGRIP_SKIP_NOTARIZE=1 to stop after signing (for a local check).
set -euo pipefail

cd "$(dirname "$0")"

identity="${WINDOWGRIP_RELEASE_IDENTITY:-}"
if [[ -z "$identity" ]]; then
    identity="$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/Developer ID Application/ { print $2; exit }')"
fi
if [[ "$identity" != "Developer ID Application"* ]]; then
    echo "No Developer ID Application identity found. Other people's Macs only run apps signed with one." >&2
    echo "Create it in Xcode > Settings > Accounts > Manage Certificates, or set WINDOWGRIP_RELEASE_IDENTITY." >&2
    exit 1
fi
profile="${WINDOWGRIP_NOTARY_PROFILE:-}"
if [[ -z "$profile" && -z "${WINDOWGRIP_SKIP_NOTARIZE:-}" ]]; then
    echo "Set WINDOWGRIP_NOTARY_PROFILE to a profile saved with 'xcrun notarytool store-credentials'." >&2
    exit 1
fi

version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Info.plist)"
release_dir="$PWD/build/release"
app="$release_dir/WindowGrip.app"
dmg="$release_dir/WindowGrip-$version.dmg"
rm -rf "$release_dir"
mkdir -p "$release_dir"

# Universal binary, assembled into the bundle by build.sh.
# Built straight into the release folder so the everyday build/WindowGrip.app
# keeps its Apple Development signature (and its Accessibility access).
WINDOWGRIP_APP_DIR="$app" WINDOWGRIP_SIGN_IDENTITY="$identity" ./build.sh --arch arm64 --arch x86_64 >/dev/null
archs="$(lipo -archs "$app/Contents/MacOS/WindowGrip")"
if [[ "$archs" != *arm64* || "$archs" != *x86_64* ]]; then
    echo "Expected a universal binary, got: $archs" >&2
    exit 1
fi

# Notarization requires the hardened runtime and a secure timestamp.
codesign --force --options runtime --timestamp --sign "$identity" "$app"
codesign --verify --strict --deep --verbose=2 "$app"

notarize() {
    xcrun notarytool submit "$1" --keychain-profile "$profile" --wait
    xcrun stapler staple "$2"
}

if [[ -z "${WINDOWGRIP_SKIP_NOTARIZE:-}" ]]; then
    zip="$release_dir/WindowGrip.zip"
    ditto -c -k --keepParent "$app" "$zip"
    notarize "$zip" "$app"
    rm "$zip"
fi

# Disk image with a shortcut to /Applications for drag-to-install.
staging="$release_dir/dmg"
mkdir -p "$staging"
ditto "$app" "$staging/WindowGrip.app"
ln -s /Applications "$staging/Applications"
hdiutil create -volname WindowGrip -srcfolder "$staging" -ov -format UDZO "$dmg" >/dev/null
rm -rf "$staging"
codesign --force --timestamp --sign "$identity" "$dmg"

if [[ -z "${WINDOWGRIP_SKIP_NOTARIZE:-}" ]]; then
    notarize "$dmg" "$dmg"
    spctl --assess --type execute --verbose=2 "$app"
    spctl --assess --type open --context context:primary-signature --verbose=2 "$dmg"
fi

printf '%s\n' "$dmg"
