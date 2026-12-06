# WindowGrip

WindowGrip is a macOS menu bar app for moving and resizing the window under your pointer with modifier keys. Snapping windows to the edges of each display is optional and off by default.

## Run locally

Requires macOS 14 or later and Xcode 15.3 or later to build.

```sh
./build.sh
open build/WindowGrip.app
```

Open WindowGrip’s settings and enable it under **System Settings → Privacy & Security → Accessibility**. `build.sh` signs with your first Apple Development identity when one is available, so rebuilds keep Accessibility access. Without one it signs ad hoc, and each rebuild needs access granted again: remove the old entry and add the current app bundle.

## Gestures

- **Move** with ⌃⌘ (Control and Command). Point anywhere inside a window, hold both keys, and move your pointer.
- **Resize** with ⌥⌘ (Option and Command). Point near a window edge or corner before holding the keys to choose what moves. Starting in the center resizes from the bottom right.
- **Snap** while moving, once **Snap at screen edges** is on in settings. Bring the pointer near the top to fill the usable display, a side for half, or a corner for a quarter. Release the modifiers to apply the preview. **Snap distance** in settings sets how close to the edge you need to be.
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

## Implementation

WindowGrip borrows Swift Shift’s responsiveness approach. The event tap passes events through, and a serial background worker applies the newest requested position so slow Accessibility writes do not queue up behind the pointer. The worker talks to the target app through macOS Accessibility. Actual movement speed depends on how quickly the target app handles those requests. [Swift Shift source](https://github.com/pablopunk/swiftshift)

WindowGrip draws its own layout picker. BetterTouchTool documents its live snap menu as part of a drag it handles and exposes individual actions through scripting. An external entry point for that live menu is absent from the documented scripting interface. [BetterTouchTool snapping menus](https://docs.folivora.ai/docs/window-snapping/snapping-menus/) · [BetterTouchTool scripting](https://docs.folivora.ai/docs/scripting/overview/)

```sh
swift test
```

## Icon

The app icon is an Icon Composer document at `Icon/WindowGrip.icon`. `build.sh` compiles it with `actool`, so it picks up the system's light, dark, and tinted styles. Exported 1024 px PNGs sit next to it for use elsewhere.

## Releasing

`release.sh` builds a universal (Apple silicon + Intel) app, signs it with a Developer ID certificate, notarizes it with Apple, and packages `build/release/WindowGrip-<version>.dmg`. People can then open it without Gatekeeper warnings.

One-time setup:

1. Join the Apple Developer Program, then create a **Developer ID Application** certificate in Xcode > Settings > Accounts > Manage Certificates.
2. Save notary credentials in your keychain (uses an app-specific password from appleid.apple.com):

   ```bash
   xcrun notarytool store-credentials windowgrip-notary
   ```

Each release: bump `CFBundleShortVersionString` and `CFBundleVersion` in `Info.plist`, then run:

```bash
WINDOWGRIP_NOTARY_PROFILE=windowgrip-notary ./release.sh
```

The script refuses to run without a Developer ID identity, and checks the result with `spctl`. Set `WINDOWGRIP_SKIP_NOTARIZE=1` to stop after signing.

Users grant Accessibility once after installing. Updating to a new version signed with the same certificate keeps that access.
