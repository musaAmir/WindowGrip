# WindowGrip

WindowGrip is a macOS menu bar app for moving and resizing the window under your pointer with modifier keys. It also previews snap layouts at the edges of each display.

## Run locally

Requires macOS 14 or later and Xcode 15.3 or later to build.

```sh
./build.sh
open build/WindowGrip.app
```

Open WindowGrip’s settings and enable it under **System Settings → Privacy & Security → Accessibility**. If an updated local build loses access, remove its previous entry and add the current app bundle.

## Gestures

- **Move** with ⌃⌘ (Control and Command). Point anywhere inside a window, hold both keys, and move your pointer.
- **Resize** with ⌥⌘ (Option and Command). Point near a window edge or corner before holding the keys to choose what moves. Starting in the center resizes from the bottom right.
- **Snap** while moving. Take the pointer to the top to fill the usable display, a side for half, or a corner for a quarter. Release the modifiers to apply the preview.
- **Choose a layout** by pausing briefly at an edge, then sliding along the edge or over a layout before releasing. The preview and the label under the picker always show where the window will land. Move back into the display to dismiss the picker and keep dragging.

  | Edge | Quick snap | Picker |
  | --- | --- | --- |
  | Top | Fill | Left half, fill, right half |
  | Left or right | That half | Upper quarter, half, lower quarter |
  | Corner | That quarter | The quarter and its two adjacent halves |
  | Bottom | Bottom half | Lower-left quarter, bottom half, lower-right quarter |

  Edges shared with another display are seams, so crossing them never triggers a snap.
- **Cancel snapping** with Escape during a move. The window stays near its last dragged position.

Use the menu bar item or the settings window to change modifiers, turn snapping or the layout picker off, raise the dragged window, or pause WindowGrip. If BetterTouchTool or Swift Shift uses the same chords, choose different chords or turn off the duplicate move and resize gestures.

## Implementation

WindowGrip borrows Swift Shift’s responsiveness approach. The event tap passes events through, and a serial background worker applies the newest requested position so slow Accessibility writes do not queue up behind the pointer. The worker talks to the target app through macOS Accessibility. Actual movement speed depends on how quickly the target app handles those requests. [Swift Shift source](https://github.com/pablopunk/swiftshift)

WindowGrip draws its own layout picker. BetterTouchTool documents its live snap menu as part of a drag it handles and exposes individual actions through scripting. An external entry point for that live menu is absent from the documented scripting interface. [BetterTouchTool snapping menus](https://docs.folivora.ai/docs/window-snapping/snapping-menus/) · [BetterTouchTool scripting](https://docs.folivora.ai/docs/scripting/overview/)

```sh
swift test
```
