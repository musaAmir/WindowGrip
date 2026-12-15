import AppKit
import ApplicationServices

struct SnapTarget {
    let layout: SnapLayout
    let frame: CGRect
}

final class AccessibleWindow: GrabbedWindow {
    private static let timeout: Float = 0.25
    private static let enhancedUI = "AXEnhancedUserInterface"
    private static let system: AXUIElement = {
        let element = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(element, timeout)
        return element
    }()

    let originalFrame: CGRect
    let canResize: Bool
    private let element: AXUIElement
    private let application: AXUIElement
    private let pid: pid_t
    private var restoreEnhancedUI = false
    private var lastPosition: CGPoint?
    private var lastRequestedSize: CGSize?
    private var actualSize: CGSize

    private init?(_ element: AXUIElement, at pointer: CGPoint, mode: GestureMode) {
        var pid: pid_t = 0
        guard AXUIElementGetPid(element, &pid) == .success, pid != getpid(),
              Self.isSettable(element, kAXPositionAttribute),
              (Self.attribute(element, "AXFullScreen") as? Bool) != true,
              let frame = Self.frame(of: element), frame.contains(pointer) else { return nil }

        let canResize = Self.isSettable(element, kAXSizeAttribute)
        guard mode == .move || canResize else { return nil }
        self.element = element
        self.application = AXUIElementCreateApplication(pid)
        self.pid = pid
        self.canResize = canResize
        self.originalFrame = frame
        self.lastPosition = frame.origin
        self.lastRequestedSize = frame.size
        self.actualSize = frame.size
    }

    static func under(_ pointer: CGPoint, mode: GestureMode) -> GrabbedWindow? {
        var hit: AXUIElement?
        if AXUIElementCopyElementAtPosition(system, Float(pointer.x), Float(pointer.y), &hit) == .success,
           let hit {
            var pid: pid_t = 0
            guard AXUIElementGetPid(hit, &pid) == .success else { return nil }
            if pid == getpid() { return OwnWindow.under(pointer, mode: mode) }
            if let window = containingWindow(hit) {
                return AccessibleWindow(window, at: pointer, mode: mode)
            }
        }

        // Some apps return an accessibility element with no window ancestor.
        // Match the topmost WindowServer window to its app's AX frame.
        guard let windows = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID
        ) as? [[String: Any]] else { return nil }
        for info in windows {
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  let bounds = info[kCGWindowBounds as String] as? [String: CGFloat],
                  let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary),
                  frame.contains(pointer),
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t else { continue }
            if pid == getpid() { return OwnWindow.under(pointer, mode: mode) }
            guard let candidates = attribute(AXUIElementCreateApplication(pid), kAXWindowsAttribute) as? [AXUIElement],
                  let window = candidates.first(where: { candidate in
                      guard let candidateFrame = Self.frame(of: candidate) else { return false }
                      return abs(candidateFrame.minX - frame.minX) <= 2
                          && abs(candidateFrame.minY - frame.minY) <= 2
                          && abs(candidateFrame.width - frame.width) <= 2
                          && abs(candidateFrame.height - frame.height) <= 2
                  }) else { return nil }
            return AccessibleWindow(window, at: pointer, mode: mode)
        }
        return nil
    }

    private static func containingWindow(_ hit: AXUIElement) -> AXUIElement? {
        if let window = element(attribute(hit, kAXWindowAttribute)) { return window }

        var current = hit
        for _ in 0..<12 {
            if (attribute(current, kAXRoleAttribute) as? String) == kAXWindowRole { return current }
            guard let parent = element(attribute(current, kAXParentAttribute)), !CFEqual(current, parent) else {
                return nil
            }
            current = parent
        }
        return nil
    }

    func begin(raise: Bool) {
        if (Self.attribute(application, Self.enhancedUI) as? Bool) == true {
            restoreEnhancedUI = AXUIElementSetAttributeValue(
                application, Self.enhancedUI as CFString, kCFBooleanFalse
            ) == .success
        }
        if raise {
            NSRunningApplication(processIdentifier: pid)?.activate()
            AXUIElementPerformAction(element, kAXRaiseAction as CFString)
        }
    }

    func end() {
        if restoreEnhancedUI {
            AXUIElementSetAttributeValue(application, Self.enhancedUI as CFString, kCFBooleanTrue)
            restoreEnhancedUI = false
        }
    }

    func move(to position: CGPoint) {
        if let lastPosition,
           abs(lastPosition.x - position.x) < 0.5,
           abs(lastPosition.y - position.y) < 0.5 { return }
        var position = position
        if let value = AXValueCreate(.cgPoint, &position),
           AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, value) == .success {
            lastPosition = position
        }
    }

    func resize(to size: CGSize, anchor: ResizeAnchor) {
        let movesOrigin = anchor.movesLeftEdge || anchor.movesTopEdge
        if writeSize(size) {
            // Read the applied size for north/west drags so the opposite
            // edge stays put when the app clamps its window size.
            actualSize = movesOrigin ? Self.size(of: element) ?? size : size
        }
        if movesOrigin { move(to: anchor.origin(from: originalFrame, size: actualSize)) }
    }

    func snap(to target: SnapTarget) {
        guard canResize else { return }
        let frame = target.frame
        if let current = Self.size(of: element) {
            let interim = CGSize(width: min(current.width, frame.width), height: min(current.height, frame.height))
            if interim != current { writeSize(interim) }
        }
        lastPosition = nil
        move(to: frame.origin)
        lastRequestedSize = nil
        writeSize(frame.size)
        lastPosition = nil
        let size = Self.size(of: element) ?? frame.size
        move(to: target.layout.align(size: size, in: frame))
    }

    @discardableResult
    private func writeSize(_ size: CGSize) -> Bool {
        guard size != lastRequestedSize else { return false }
        var size = size
        guard let value = AXValueCreate(.cgSize, &size),
              AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, value) == .success else {
            return false
        }
        lastRequestedSize = size
        return true
    }

    private static func frame(of element: AXUIElement) -> CGRect? {
        guard let value = value(attribute(element, kAXPositionAttribute)), let size = size(of: element) else {
            return nil
        }
        var position = CGPoint.zero
        guard AXValueGetValue(value, .cgPoint, &position) else { return nil }
        return CGRect(origin: position, size: size)
    }

    private static func size(of element: AXUIElement) -> CGSize? {
        guard let value = value(attribute(element, kAXSizeAttribute)) else { return nil }
        var size = CGSize.zero
        guard AXValueGetValue(value, .cgSize, &size) else { return nil }
        return size
    }

    private static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }

    private static func isSettable(_ element: AXUIElement, _ name: String) -> Bool {
        var settable = DarwinBoolean(false)
        return AXUIElementIsAttributeSettable(element, name as CFString, &settable) == .success && settable.boolValue
    }

    private static func value(_ value: CFTypeRef?) -> AXValue? {
        guard let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        return (value as! AXValue)
    }

    private static func element(_ value: CFTypeRef?) -> AXUIElement? {
        guard let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }
}
