import CoreGraphics
import Foundation

// The event tap submits positions and returns immediately. The worker keeps
// at most one waiting write while a target app handles synchronous AX messages.
final class WindowGesture {
    private enum Request {
        case drag(CGPoint)
        case finish(CGPoint, SnapTarget?)
        case cancel
    }

    private static let worker = DispatchQueue(label: "com.amirmusa.windowgrip.window-access", qos: .userInteractive)
    private let lock = NSLock()
    private var pending: Request?
    private var drainScheduled = false

    let mode: GestureMode
    let start: CGPoint

    // Only the worker accesses the target window and its geometry.
    private var window: AccessibleWindow?
    private var resizeAnchor: ResizeAnchor?
    private var hasBegunWindowChanges = false
    private var shouldRaise = false

    init(mode: GestureMode, start: CGPoint) {
        self.mode = mode
        self.start = start
    }

    func begin(raise: Bool, onReady: @escaping (Bool, Bool) -> Void) {
        Self.worker.async {
            self.window = AccessibleWindow.under(self.start, mode: self.mode)
            guard let window = self.window else {
                DispatchQueue.main.async { onReady(false, false) }
                return
            }
            if self.mode == .resize {
                self.resizeAnchor = ResizeAnchor(pointer: self.start, frame: window.originalFrame)
            }
            let canResize = window.canResize
            DispatchQueue.main.async { onReady(true, canResize) }
            self.shouldRaise = raise
        }
    }

    static func afterPendingWrites(_ completion: @escaping () -> Void) {
        worker.async { DispatchQueue.main.async { completion() } }
    }

    func update(at point: CGPoint) {
        submit(.drag(point))
    }

    func finish(at point: CGPoint, snap: SnapTarget?) {
        submit(.finish(point, snap))
    }

    func cancel() {
        submit(.cancel)
    }

    private func submit(_ request: Request) {
        lock.lock()
        pending = request
        let needsDrain = !drainScheduled
        drainScheduled = true
        lock.unlock()

        if needsDrain { Self.worker.async { self.drain() } }
    }

    private func drain() {
        lock.lock()
        let request = pending
        pending = nil
        drainScheduled = false
        lock.unlock()

        guard let request, let window else { return }
        switch request {
        case let .drag(point):
            beginWindowChanges(window)
            applyDrag(at: point, to: window)
        case let .finish(point, target):
            beginWindowChanges(window)
            if let target, window.canResize {
                window.snap(to: target)
            } else {
                applyDrag(at: point, to: window)
            }
            closeWindow()
        case .cancel:
            closeWindow()
        }
    }

    private func beginWindowChanges(_ window: AccessibleWindow) {
        guard !hasBegunWindowChanges else { return }
        window.begin(raise: shouldRaise)
        hasBegunWindowChanges = true
    }

    private func applyDrag(at point: CGPoint, to window: AccessibleWindow) {
        let delta = CGPoint(x: point.x - start.x, y: point.y - start.y)
        let frame = window.originalFrame
        if let resizeAnchor {
            window.resize(to: resizeAnchor.size(from: frame, delta: delta), anchor: resizeAnchor)
        } else {
            window.move(to: CGPoint(x: frame.minX + delta.x, y: frame.minY + delta.y))
        }
    }

    private func closeWindow() {
        if hasBegunWindowChanges { window?.end() }
        window = nil
        hasBegunWindowChanges = false
    }
}
