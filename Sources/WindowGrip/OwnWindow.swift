import AppKit

// What a gesture needs from the window it holds. Frames use AX and Quartz
// coordinates, which count down from the primary display's top edge.
protocol GrabbedWindow: AnyObject {
    var originalFrame: CGRect { get }
    var canResize: Bool { get }
    func begin(raise: Bool)
    func end()
    func move(to position: CGPoint)
    func resize(to size: CGSize, anchor: ResizeAnchor)
    func snap(to target: SnapTarget)
}

// WindowGrip's own windows (Settings, About). Accessibility skips our process so
// gestures never land on the snap overlays; these are driven through AppKit instead.
// Called from the gesture worker, so every window access hops to the main thread.
final class OwnWindow: GrabbedWindow {
    let originalFrame: CGRect
    let canResize: Bool
    private let window: NSWindow

    private init(window: NSWindow, frame: CGRect, canResize: Bool) {
        self.window = window
        self.originalFrame = frame
        self.canResize = canResize
    }

    static func under(_ pointer: CGPoint, mode: GestureMode) -> OwnWindow? {
        onMain {
            guard let top = NSScreen.screens.first?.frame.maxY else { return nil }
            // orderedWindows runs front to back, so the first match is the one on top.
            for window in NSApp.orderedWindows where window.isVisible && !window.isMiniaturized {
                let frame = DisplayGeometry.flip(window.frame, around: top)
                guard frame.contains(pointer) else { continue }
                guard window.level == .normal, window.styleMask.contains(.titled),
                      !window.styleMask.contains(.fullScreen) else { return nil }
                let canResize = window.styleMask.contains(.resizable)
                guard mode == .move || canResize else { return nil }
                return OwnWindow(window: window, frame: frame, canResize: canResize)
            }
            return nil
        }
    }

    func begin(raise: Bool) {
        guard raise else { return }
        Self.onMain {
            NSApp.activate()
            window.makeKeyAndOrderFront(nil)
        }
    }

    func end() {}

    func move(to position: CGPoint) {
        Self.onMain {
            setFrame(CGRect(origin: position, size: window.frame.size))
        }
    }

    func resize(to size: CGSize, anchor: ResizeAnchor) {
        Self.onMain {
            let size = clamped(size)
            setFrame(CGRect(origin: anchor.origin(from: originalFrame, size: size), size: size))
        }
    }

    func snap(to target: SnapTarget) {
        guard canResize else { return }
        Self.onMain {
            let size = clamped(target.frame.size)
            setFrame(CGRect(origin: target.layout.align(size: size, in: target.frame), size: size))
        }
    }

    @MainActor
    private func setFrame(_ frame: CGRect) {
        guard let top = NSScreen.screens.first?.frame.maxY else { return }
        let target = DisplayGeometry.flip(frame, around: top)
        if target != window.frame { window.setFrame(target, display: true) }
    }

    // Keeps the size the window itself allows, as an app does when AX asks for too little.
    @MainActor
    private func clamped(_ size: CGSize) -> CGSize {
        let content = window.frameRect(forContentRect: CGRect(origin: .zero, size: window.contentMinSize)).size
        let minimum = CGSize(width: max(window.minSize.width, content.width),
                             height: max(window.minSize.height, content.height))
        return CGSize(width: min(max(size.width, minimum.width), window.maxSize.width),
                      height: min(max(size.height, minimum.height), window.maxSize.height))
    }

    private static func onMain<T>(_ body: @MainActor () -> T) -> T {
        if Thread.isMainThread { return MainActor.assumeIsolated(body) }
        return DispatchQueue.main.sync { MainActor.assumeIsolated(body) }
    }
}
