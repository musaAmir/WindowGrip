#!/bin/bash
# Builds a WindowGrip release and puts it into the website, ready to deploy:
#
#   website/downloads/WindowGrip-<version>.dmg   styled, signed, notarized installer
#   website/updates/WindowGrip-<version>.zip     Sparkle update archive (+ .md notes)
#   website/appcast.xml                          signed Sparkle feed
#
# Everything is universal, Developer ID–signed with the hardened runtime and a
# secure timestamp, notarized and stapled, and checked with Gatekeeper.
#
# One-time setup (README > Releasing): a Developer ID Application certificate,
# notary credentials (xcrun notarytool store-credentials), and the Sparkle key
# com.amirmusa.windowgrip.sparkle in the login keychain.
#
# Usage: bump CFBundleShortVersionString and CFBundleVersion in Info.plist, then
#   WINDOWGRIP_NOTARY_PROFILE=windowgrip-notary ./release.sh ReleaseNotes/<version>.md
set -euo pipefail

cd "$(dirname "$0")"
root="$PWD"
site="$root/website"
site_url="https://windowgrip.vercel.app"
sparkle_account="com.amirmusa.windowgrip.sparkle"
sparkle_tools="$root/.build/artifacts/sparkle/Sparkle/bin"

notes="${1:-}"
if [[ -z "$notes" || ! -f "$notes" ]]; then
    echo "Usage: $0 ReleaseNotes/<version>.md" >&2
    exit 2
fi
identity="${WINDOWGRIP_RELEASE_IDENTITY:-}"
if [[ -z "$identity" ]]; then
    identity="$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/Developer ID Application/ { print $2; exit }')"
fi
if [[ "$identity" != "Developer ID Application"* ]]; then
    echo "No Developer ID Application identity found. Other people's Macs only run apps signed with one." >&2
    exit 1
fi
profile="${WINDOWGRIP_NOTARY_PROFILE:?Set WINDOWGRIP_NOTARY_PROFILE to a profile saved with xcrun notarytool store-credentials}"

version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Info.plist)"
build="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' Info.plist)"
feed="$(/usr/libexec/PlistBuddy -c 'Print :SUFeedURL' Info.plist)"
archive="$site/updates/WindowGrip-$version.zip"
dmg="$site/downloads/WindowGrip-$version.dmg"
if [[ "$feed" != "$site_url/appcast.xml" ]]; then
    echo "SUFeedURL ($feed) doesn't match $site_url/appcast.xml." >&2
    exit 1
fi
if [[ -e "$archive" ]]; then
    echo "$archive already exists. Published updates never change; bump the version." >&2
    exit 1
fi
if [[ -f "$site/appcast.xml" ]]; then
    python3 - "$site/appcast.xml" "$build" <<'PY'
import sys, xml.etree.ElementTree as ET
ns = "{http://www.andymatuschak.org/xml-namespaces/sparkle}"
builds = [int(i.findtext(ns + "version") or i.find("enclosure").get(ns + "version"))
          for i in ET.parse(sys.argv[1]).findall("./channel/item")]
if builds and int(sys.argv[2]) <= max(builds):
    sys.exit(f"CFBundleVersion must be greater than {max(builds)}, the newest build in the feed.")
PY
fi

swift package resolve >/dev/null
public_key="$("$sparkle_tools/generate_keys" --account "$sparkle_account" -p)" || {
    echo "The Sparkle update key is missing from the keychain. Restore it from your backup; never generate a new one for a published app." >&2
    exit 1
}
if [[ "$public_key" != "$(/usr/libexec/PlistBuddy -c 'Print :SUPublicEDKey' Info.plist)" ]]; then
    echo "The keychain's Sparkle key doesn't match SUPublicEDKey in Info.plist." >&2
    exit 1
fi

work="$root/build/release"
rm -rf "$work"
mkdir -p "$work" "$site/updates" "$site/downloads"
app="$work/WindowGrip.app"

# Universal app; build.sh signs Sparkle's helpers, the framework and the app inside-out.
WINDOWGRIP_APP_DIR="$app" WINDOWGRIP_SIGN_IDENTITY="$identity" WINDOWGRIP_TIMESTAMP=1 \
    ./build.sh --arch arm64 --arch x86_64 >/dev/null
archs="$(lipo -archs "$app/Contents/MacOS/WindowGrip")"
if [[ "$archs" != *arm64* || "$archs" != *x86_64* ]]; then
    echo "Expected a universal binary, got: $archs" >&2
    exit 1
fi
codesign --verify --strict --deep --verbose=2 "$app"

notarize() {
    xcrun notarytool submit "$1" --keychain-profile "$profile" --wait --output-format json > "$work/notary.json"
    python3 -c 'import json,sys; r=json.load(open(sys.argv[1])); sys.exit(0 if r.get("status")=="Accepted" else "Notarization failed; see: xcrun notarytool log "+str(r.get("id"))+" --keychain-profile <profile>")' "$work/notary.json"
}

ditto -c -k --keepParent "$app" "$work/notarize.zip"
notarize "$work/notarize.zip"
xcrun stapler staple "$app"
spctl --assess --type execute --verbose=2 "$app"

# The update archive is made after stapling; Sparkle signs these exact bytes.
ditto -c -k --sequesterRsrc --keepParent "$app" "$archive"
cp "$notes" "$site/updates/WindowGrip-$version.md"
"$sparkle_tools/generate_appcast" --account "$sparkle_account" --maximum-deltas 0 \
    --download-url-prefix "$site_url/updates/" --embed-release-notes --link "$site_url/" \
    -o "$site/appcast.xml" "$site/updates"
"$sparkle_tools/sign_update" --account "$sparkle_account" "$site/appcast.xml"
"$sparkle_tools/sign_update" --account "$sparkle_account" --verify "$site/appcast.xml"
python3 - "$site/appcast.xml" "$archive" "$build" "$version" "$site_url/updates/WindowGrip-$version.zip" <<'PY'
import base64, os, sys, xml.etree.ElementTree as ET
feed, archive, build, version, url = sys.argv[1:]
ns = "{http://www.andymatuschak.org/xml-namespaces/sparkle}"
items = [i for i in ET.parse(feed).findall("./channel/item") if (i.findtext(ns + "version") or "") == build]
assert len(items) == 1, "the feed needs exactly one item for this build"
enclosure = items[0].find("enclosure")
assert enclosure.get("url") == url, enclosure.get("url")
assert enclosure.get("length") == str(os.path.getsize(archive)), "length mismatch"
assert len(base64.b64decode(enclosure.get(ns + "edSignature"))) == 64, "missing EdDSA signature"
assert items[0].findtext(ns + "shortVersionString") == version
print(f"Feed OK: {version} ({build}) -> {url}")
PY

# Styled installer disk image, signed, notarized and stapled.
WINDOWGRIP_NOTARY_PROFILE="$profile" packaging/make-dmg.sh "$app" "$dmg" "$identity"

# Point the website's download buttons at this version.
sed -i '' -E "s/WindowGrip-[0-9]+\.[0-9]+\.[0-9]+\.dmg/WindowGrip-$version.dmg/g; s/v[0-9]+\.[0-9]+\.[0-9]+( ·| <span>)/v$version\1/g" "$site/index.html"

ls -l "$dmg" "$archive" "$site/appcast.xml"
echo "Release $version ($build) is in website/. Review, commit and push to deploy."
