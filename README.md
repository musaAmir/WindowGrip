# WindowGrip

WindowGrip is a macOS menu bar app for moving and resizing the window under your pointer with modifier keys. Snapping windows to the edges of each display is optional and off by default.

[Download the current Mac release](https://windowgrip.vercel.app/) · [Report a bug or suggest a feature](https://github.com/musaAmir/WindowGrip/issues/new/choose)

The source on main previews 1.1.3. The website and in-app updater still offer 1.0.1, which uses Control–Command for Move and Option–Command for Resize by default.

![WindowGrip shortcut settings](Docs/Settings.png)

## Run locally

Requires macOS 14 or later and Xcode 26 or later to build.

```sh
./build.sh
open build/WindowGrip.app
```

Open WindowGrip’s settings and enable it under **System Settings → Privacy & Security → Accessibility**. `build.sh` signs with your first Apple Development identity when one is available, so rebuilds keep Accessibility access. Without one it signs ad hoc, and each rebuild needs access granted again: remove the old entry and add the current app bundle.

## Gestures

- **Move** with ⌥⌘ (Option and Command). Point anywhere inside a window, hold both keys, and move your pointer.
- **Resize** with ⌃⌘ (Control and Command). Point near a window edge or corner before holding the keys to choose what moves. Starting in the center resizes from the bottom right.
- **Snap** while moving, once **Snap at screen edges** is on in settings. Bring the pointer near the top to fill the usable display, a side for half, or a corner for a quarter. Release the modifiers to apply the preview. Set **Snap distance** from 4 to 300 points to choose how far from an edge snapping starts.
- **Choose a layout** from the picker that appears with the preview. Slide along the edge or over a layout before releasing. Sliding along an edge into a corner switches to the corner's layouts. The preview and the label under the picker always show where the window will land. Move back into the display to dismiss the picker and keep dragging.

  | Edge | Quick snap | Picker |
  | --- | --- | --- |
  | Top | Fill | Left half, fill, right half |
  | Left or right | That half | Upper quarter, half, lower quarter |
  | Corner | That quarter | The quarter and its two adjacent halves |
  | Bottom | Bottom half | Lower-left quarter, bottom half, lower-right quarter |

  These are the defaults. In the snap zone list you can turn each edge and corner on or off, choose which layouts its picker offers, and choose which of them is selected when you arrive and applied on a quick release (or **None**). Choosing a quick-snap layout adds it to the picker; unchecking it sets quick snap to None. A zone with nothing to apply acts as if it's off, and a disabled corner falls back to the nearer edge. **Center** puts the window in the middle of the display at the size set by **Center size** (75% by default).

  Sides shared with another display snap like outer edges, so a middle display's sides work too. Dragging a window across to the next display briefly shows a preview, and releasing within the snap distance snaps it there. Turn off **Snap at edges between displays** to move windows across without previews.

  If you use hot corners, reaching the exact corner during a drag can also trigger them. A larger snap distance lets you snap to a corner without reaching it.
- **Cancel snapping** with Escape during a move. The window stays near its last dragged position.

Use the menu bar item or the settings window to change modifiers, turn snapping on or off, raise the dragged window, or pause WindowGrip. If BetterTouchTool or Swift Shift uses the same chords, choose different chords or turn off the duplicate move and resize gestures.

## Feedback

Use **Send Feedback** in the menu bar or **Settings → About** to open GitHub Issues. Review the report before posting and remove private information from screenshots.

The app and website share `website/feedback/config.json`. To offer email, set `email` to a public support address and rebuild the app. Sparkle and its dependencies are covered by [third-party notices](ThirdParty/Sparkle-LICENSE).

## Tests

Run `swift test` in a logged-in Mac desktop session and `node --test Tests/Website/feedback.test.cjs` for website feedback.

## Releasing

The maintainer needs a Developer ID Application certificate, the original Sparkle signing key and a saved Apple notary profile. Increment both versions in `Info.plist` and add release notes before running the release script.

```sh
WINDOWGRIP_NOTARY_PROFILE=windowgrip-notary ./release.sh ReleaseNotes/1.1.3.md
```

Verify the stapled DMG, signed Sparkle archive and appcast in `website/` before deploying.
