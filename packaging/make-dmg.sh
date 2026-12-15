#!/bin/bash
# Wraps a notarized WindowGrip.app in the styled installer disk image, then signs,
# notarizes, staples and checks the image with Gatekeeper. Called by release.sh;
# can be run on its own to redo just the installer:
#   WINDOWGRIP_NOTARY_PROFILE=windowgrip-notary packaging/make-dmg.sh build/release/WindowGrip.app website/downloads/WindowGrip-1.0.0.dmg "Developer ID Application: …"
set -euo pipefail

cd "$(dirname "$0")/.."
app="$1"
dmg="$2"
identity="$3"
profile="${WINDOWGRIP_NOTARY_PROFILE:?Set WINDOWGRIP_NOTARY_PROFILE}"
volume="WindowGrip"
mount="/Volumes/$volume"
work="$(mktemp -d "${TMPDIR:-/tmp}/windowgrip-dmg.XXXXXX")"
# With "open folders in tabs" on, Finder opens the disk as a tab in another window and the
# layout below lands there instead of in the image. Turn it off while we work.
spawn_tab="$(defaults read com.apple.finder FinderSpawnTab 2>/dev/null || echo unset)"
restore() {
    hdiutil detach "$mount" >/dev/null 2>&1 || true
    rm -rf "$work"
    case "$spawn_tab" in
        unset) defaults delete com.apple.finder FinderSpawnTab 2>/dev/null || true ;;
        1) defaults write com.apple.finder FinderSpawnTab -bool true ;;
        *) defaults write com.apple.finder FinderSpawnTab -bool false ;;
    esac
}
trap restore EXIT
defaults write com.apple.finder FinderSpawnTab -bool false

xcrun stapler validate "$app" >/dev/null
if [[ -e "$mount" ]]; then
    echo "Eject the mounted \"$volume\" volume first." >&2
    exit 1
fi

rw="$work/rw.dmg"
hdiutil create -size 60m -fs HFS+ -volname "$volume" -ov "$rw" >/dev/null 2>&1
hdiutil attach "$rw" -readwrite -noverify -noautoopen >/dev/null 2>&1
ditto "$app" "$mount/WindowGrip.app"
ln -s /Applications "$mount/Applications"
mkdir "$mount/.background"
cp packaging/dmg-background.tiff "$mount/.background/background.tiff"
cp Icon/WindowGrip.icns "$mount/.VolumeIcon.icns"
SetFile -a C "$mount"

# Finder takes a moment to notice a freshly mounted disk.
for _ in $(seq 1 20); do
    osascript -e "tell application \"Finder\" to exists disk \"$volume\"" 2>/dev/null | grep -q true && break
    sleep 0.5
done

# Icon centres match packaging/make-dmg-background.py.
osascript <<OSA
tell application "Finder"
    tell disk "$volume"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set bounds of container window to {200, 120, 840, 548}
        set viewOptions to the icon view options of container window
        set arrangement of viewOptions to not arranged
        set icon size of viewOptions to 112
        set text size of viewOptions to 13
        set background picture of viewOptions to file ".background:background.tiff"
        set position of item "WindowGrip.app" of container window to {160, 200}
        set position of item "Applications" of container window to {480, 200}
        update without registering applications
        delay 1
        close
    end tell
end tell
OSA
# Finder writes .DS_Store lazily; wait until it holds the icon view with the background.
layout_saved=""
for _ in $(seq 1 30); do
    python3 - "$mount/.DS_Store" <<'PY' 2>/dev/null && { layout_saved=1; break; }
import plistlib, re, sys
data = open(sys.argv[1], "rb").read()
for m in re.finditer(rb"bplist00", data):
    for end in range(m.start() + 40, min(len(data), m.start() + 4000)):
        try:
            view = plistlib.loads(data[m.start():end])
        except Exception:
            continue
        if view.get("backgroundType") == 2 and view.get("iconSize") == 112:
            sys.exit(0)
        break
sys.exit(1)
PY
    sleep 0.5
done
[[ -n "$layout_saved" ]] || { echo "Finder didn't save the installer layout (background, icon size)." >&2; exit 1; }
chmod -Rf go-w "$mount" || true
sync
hdiutil detach "$mount" >/dev/null

# Older installers stay in place so links to them keep working.
mkdir -p "$(dirname "$dmg")"
rm -f "$dmg"
hdiutil convert "$rw" -format UDZO -imagekey zlib-level=9 -o "$dmg" >/dev/null 2>&1
codesign --force --timestamp --sign "$identity" "$dmg"
xcrun notarytool submit "$dmg" --keychain-profile "$profile" --wait --output-format json > "$work/notary.json"
python3 -c 'import json,sys; r=json.load(open(sys.argv[1])); sys.exit(0 if r.get("status")=="Accepted" else "Notarization failed: "+str(r))' "$work/notary.json"
xcrun stapler staple "$dmg"
spctl --assess --type open --context context:primary-signature --verbose=2 "$dmg"
