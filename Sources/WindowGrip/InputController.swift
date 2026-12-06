import AppKit
import ApplicationServices

final class InputController {
    private struct Input {
        let type: CGEventType
        let flags: CGEventFlags
        let pointer: CGPoint
    }

    private struct Armed {
        let mode: GestureMode
        let modifiers: CGEventFlags
        let pointer: CGPoint
    }

    private final class Active {
        let armed: Armed
        let gesture: WindowGesture
        let displays: [DisplayGeometry]
        var pointer: CGPoint
        var guide: SnapGuide?
        var canSnap = true

        init(armed: Armed, pointer: CGPoint, displays: [DisplayGeometry]) {
            self.armed = armed
            self.gesture = WindowGesture(mode: armed.mode, start: armed.pointer)
            self.pointer = pointer
            self.displays = displays
        }
    }

    private let settings: SettingsModel
    private let panels = SnapPanels()
    private var tap: CFMachPort?
    private var tapSource: CFRunLoopSource?
    private var permissionCheck: Timer?
    private var armed: Armed?
    private var active: Active?
    private var previousFlags: CGEventFlags = []
    private var blockedUntilRelease = false
    private var pendingInput: [Input] = []
    private var inputScheduled = false
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []

    init(settings: SettingsModel) {
        self.settings = settings
    }

    func start() {
        settings.didChange = { [weak self] in
            self?.cancelGesture()
            self?.refresh()
        }

        let workspace = NSWorkspace.shared.notificationCenter
        observe(workspace, NSWorkspace.activeSpaceDidChangeNotification) { $0.rebuildTap() }
        observe(workspace, NSWorkspace.sessionDidResignActiveNotification) { $0.cancelGesture() }
        observe(workspace, NSWorkspace.sessionDidBecomeActiveNotification) { $0.rebuildTap() }
        observe(workspace, NSWorkspace.willSleepNotification) { $0.cancelGesture() }
        observe(workspace, NSWorkspace.didWakeNotification) { $0.rebuildTap() }
        observe(.default, NSApplication.didChangeScreenParametersNotification) { $0.rebuildTap() }

        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in self?.refresh() }
        permissionCheck = timer
        RunLoop.main.add(timer, forMode: .common)
        refresh()
    }

    func stop() {
        permissionCheck?.invalidate()
        permissionCheck = nil
        for (center, observer) in observers { center.removeObserver(observer) }
        observers.removeAll()
        settings.didChange = nil
        cancelGesture()
        removeTap()
    }

    func refresh() {
        guard AXIsProcessTrusted() else {
            if tap != nil { cancelGesture(); removeTap() }
            settings.setStatus(.needsAccessibility)
            return
        }

        if settings.paused {
            removeTap()
            settings.setStatus(.paused)
            return
        }

        if let tap, !CFMachPortIsValid(tap) {
            cancelGesture()
            removeTap()
        }
        if tap == nil { installTap() }
        if let tap {
            if !CGEvent.tapIsEnabled(tap: tap) { CGEvent.tapEnable(tap: tap, enable: true) }
            settings.setStatus(CGEvent.tapIsEnabled(tap: tap) ? .active : .unavailable)
        } else {
            settings.setStatus(.unavailable)
        }
    }

    private func observe(
        _ center: NotificationCenter, _ name: Notification.Name, _ action: @escaping (InputController) -> Void
    ) {
        let observer = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            if let self { action(self) }
        }
        observers.append((center, observer))
    }

    private func rebuildTap() {
        cancelGesture()
        removeTap()
        refresh()
    }

    private func installTap() {
        let types: [CGEventType] = [
            .flagsChanged, .keyDown, .mouseMoved, .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel
        ]
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask,
            callback: { _, type, event, context in
                if let context {
                    Unmanaged<InputController>.fromOpaque(context).takeUnretainedValue().enqueue(type, event: event)
                }
                return Unmanaged.passUnretained(event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ), let source = CFMachPortCreateRunLoopSource(nil, tap, 0) else { return }

        self.tap = tap
        tapSource = source
        let flags = CGEventSource.flagsState(.combinedSessionState).intersection(ModifierKey.mask)
        previousFlags = flags
        blockedUntilRelease = !flags.isEmpty
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    private func removeTap() {
        if let tap { CFMachPortInvalidate(tap) }
        if let tapSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), tapSource, .commonModes) }
        tap = nil
        tapSource = nil
        pendingInput.removeAll(keepingCapacity: true)
    }

    private func enqueue(_ type: CGEventType, event: CGEvent) {
        // The tap runs on the main run loop. Ordinary pointer movement with no
        // pending chord is the common case, so skip it without scheduling work.
        if type == .mouseMoved, armed == nil, active == nil, pendingInput.isEmpty { return }
        let pointer = type == .flagsChanged ? CGEvent(source: nil)?.location ?? event.location : event.location
        let input = Input(type: type, flags: event.flags.intersection(ModifierKey.mask), pointer: pointer)
        if type == .mouseMoved, let last = pendingInput.indices.last, pendingInput[last].type == .mouseMoved {
            pendingInput[last] = input
        } else {
            pendingInput.append(input)
        }
        guard !inputScheduled else { return }
        inputScheduled = true
        DispatchQueue.main.async { [weak self] in self?.drainInput() }
    }

    private func drainInput() {
        let batch = pendingInput
        pendingInput.removeAll(keepingCapacity: true)
        inputScheduled = false
        for input in batch { receive(input) }
    }

    private func receive(_ input: Input) {
        let flags = input.flags
        switch input.type {
        case .flagsChanged:
            modifiersChanged(to: flags, pointer: input.pointer)
        case .mouseMoved:
            pointerMoved(to: input.pointer, flags: flags)
        case .keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel:
            if active != nil || armed != nil { cancelGesture() }
            blockedUntilRelease = !flags.isEmpty
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            cancelGesture()
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
        default:
            break
        }
    }

    private func modifiersChanged(to flags: CGEventFlags, pointer: CGPoint) {
        let hasNewModifier = !flags.subtracting(previousFlags).isEmpty
        previousFlags = flags

        if let active, flags != active.armed.modifiers {
            if flags.isSuperset(of: active.armed.modifiers) {
                cancelGesture()
            } else {
                finish(active)
            }
        }
        if armed?.modifiers != flags { armed = nil }
        if flags.isEmpty { blockedUntilRelease = false }

        guard active == nil, !blockedUntilRelease, hasNewModifier,
              let mode = settings.mode(for: flags), !Self.isMouseButtonDown else { return }
        armed = Armed(mode: mode, modifiers: flags, pointer: pointer)
    }

    private func pointerMoved(to pointer: CGPoint, flags: CGEventFlags) {
        if let active {
            // Recover from a missed flagsChanged event without snapping later.
            guard flags == active.armed.modifiers else { cancelGesture(); return }
            active.pointer = pointer
            active.gesture.update(at: pointer)
            active.guide?.update(at: pointer)
            return
        }

        guard let armed, flags == armed.modifiers,
              hypot(pointer.x - armed.pointer.x, pointer.y - armed.pointer.y) >= 2 else { return }
        self.armed = nil
        let displays = armed.mode == .move && settings.snapping ? DisplayGeometry.current() : []
        let active = Active(armed: armed, pointer: pointer, displays: displays)
        self.active = active
        active.gesture.begin(raise: settings.raiseWindow) { [weak self, weak active] foundWindow, canResize in
            guard let self, let active, self.active === active else { return }
            guard foundWindow else { self.cancelGesture(); return }
            active.canSnap = canResize
            guard canResize, !active.displays.isEmpty else { return }
            let tracker = SnapTracker(
                displays: active.displays, distance: self.settings.snapDistanceValue,
                seams: self.settings.snapBetweenDisplays, showsPicker: self.settings.layoutPicker,
                zones: self.settings.zones
            )
            let guide = SnapGuide(panels: self.panels, tracker: tracker)
            active.guide = guide
            guide.update(at: active.pointer)
        }
        active.gesture.update(at: pointer)
    }

    private func finish(_ active: Active) {
        let target: SnapTarget?
        if let guide = active.guide {
            target = guide.target
        } else if active.canSnap {
            target = DisplayGeometry.quickTarget(
                at: active.pointer, in: active.displays,
                distance: settings.snapDistanceValue, seams: settings.snapBetweenDisplays,
                zones: settings.zones
            )
        } else {
            target = nil
        }
        active.guide?.clear()
        active.gesture.finish(at: active.pointer, snap: target)
        self.active = nil
    }

    private func cancelGesture() {
        armed = nil
        active?.guide?.clear()
        active?.gesture.cancel()
        active = nil
        blockedUntilRelease = !previousFlags.isEmpty
    }

    private static var isMouseButtonDown: Bool {
        [.left, .right, .center].contains { CGEventSource.buttonState(.combinedSessionState, button: $0) }
    }
}
