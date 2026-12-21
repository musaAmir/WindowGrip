import ApplicationServices
import SwiftUI

enum ModifierKey: String, CaseIterable {
    case control = "Control"
    case option = "Option"
    case shift = "Shift"
    case command = "Command"
    case function = "Fn"

    var flag: CGEventFlags {
        switch self {
        case .control: .maskControl
        case .option: .maskAlternate
        case .shift: .maskShift
        case .command: .maskCommand
        case .function: .maskSecondaryFn
        }
    }

    var symbol: String {
        switch self {
        case .control: "⌃"
        case .option: "⌥"
        case .shift: "⇧"
        case .command: "⌘"
        case .function: "fn"
        }
    }

    static let mask = allCases.reduce(into: CGEventFlags()) { $0.insert($1.flag) }

    static func symbols(for flags: CGEventFlags) -> String {
        allCases.filter { flags.contains($0.flag) }.map(\.symbol).joined()
    }
}

final class SettingsModel: ObservableObject {
    enum MonitoringStatus: Equatable {
        case needsAccessibility
        case unavailable
        case active
        case paused
    }

    private let defaults: UserDefaults
    var didChange: (() -> Void)?

    @Published private(set) var move: CGEventFlags
    @Published private(set) var resize: CGEventFlags
    @Published private(set) var shortcutFeedback: String?
    @Published private(set) var status: MonitoringStatus = .needsAccessibility

    @Published var snapping: Bool {
        didSet { defaults.set(snapping, forKey: "snapping"); didChange?() }
    }

    // How close to a display edge, in points, the pointer must be to snap.
    static let snapDistanceRange: ClosedRange<Double> = 4...300

    @Published var snapDistance: Double {
        didSet { defaults.set(snapDistance, forKey: "snapDistance"); didChange?() }
    }

    @Published var snapBetweenDisplays: Bool {
        didSet { defaults.set(snapBetweenDisplays, forKey: "snapBetweenDisplays"); didChange?() }
    }

    var snapDistanceValue: CGFloat {
        CGFloat(min(max(snapDistance, Self.snapDistanceRange.lowerBound), Self.snapDistanceRange.upperBound))
    }

    @Published private(set) var zones: SnapZones

    @Published var raiseWindow: Bool {
        didSet { defaults.set(raiseWindow, forKey: "raiseWindow"); didChange?() }
    }

    @Published var paused: Bool {
        didSet { defaults.set(paused, forKey: "paused"); didChange?() }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            "move": Int(CGEventFlags([.maskAlternate, .maskCommand]).rawValue),
            "resize": Int(CGEventFlags([.maskControl, .maskCommand]).rawValue),
            "snapping": false,
            "snapDistance": 20.0,
            "snapBetweenDisplays": true,
            "raiseWindow": false,
            "paused": false
        ])
        move = CGEventFlags(rawValue: UInt64(defaults.integer(forKey: "move")))
        resize = CGEventFlags(rawValue: UInt64(defaults.integer(forKey: "resize")))
        snapping = defaults.bool(forKey: "snapping")
        snapDistance = defaults.double(forKey: "snapDistance")
        snapBetweenDisplays = defaults.bool(forKey: "snapBetweenDisplays")
        raiseWindow = defaults.bool(forKey: "raiseWindow")
        paused = defaults.bool(forKey: "paused")
        zones = defaults.data(forKey: "snapZones")
            .flatMap { try? JSONDecoder().decode(SnapZones.self, from: $0) } ?? .standard
    }

    func setZone(_ edge: SnapEdge, enabled: Bool) {
        updateZones { $0[edge].enabled = enabled }
    }

    // Choosing a quick-snap layout adds it to the zone's picker.
    func setZone(_ edge: SnapEdge, layout: SnapLayout?) {
        updateZones {
            $0[edge].layout = layout
            if let layout { $0[edge].picker.insert(layout) }
        }
    }

    // Removing the quick-snap layout from the picker leaves quick snap at None.
    func setZone(_ edge: SnapEdge, offers layout: SnapLayout, _ offered: Bool) {
        updateZones {
            if offered {
                $0[edge].picker.insert(layout)
            } else {
                $0[edge].picker.remove(layout)
                if $0[edge].layout == layout { $0[edge].layout = nil }
            }
        }
    }

    func setCenterScale(_ scale: Double) {
        updateZones { $0.centerScale = scale }
    }

    func resetZones() {
        updateZones { $0 = .standard }
    }

    private func updateZones(_ change: (inout SnapZones) -> Void) {
        var updated = zones
        change(&updated)
        guard updated != zones else { return }
        zones = updated
        if let data = try? JSONEncoder().encode(updated) { defaults.set(data, forKey: "snapZones") }
        didChange?()
    }

    func chord(for mode: GestureMode) -> CGEventFlags {
        mode == .move ? move : resize
    }

    func mode(for flags: CGEventFlags) -> GestureMode? {
        if flags == move { return .move }
        if flags == resize { return .resize }
        return nil
    }

    func toggle(_ key: ModifierKey, for mode: GestureMode) {
        let chord = chord(for: mode).symmetricDifference(key.flag)
        guard !chord.isEmpty else {
            shortcutFeedback = "Choose at least one modifier for each gesture."
            return
        }
        let otherMode: GestureMode = mode == .move ? .resize : .move
        guard chord != self.chord(for: otherMode) else {
            shortcutFeedback = "Move and Resize need different modifiers."
            return
        }

        if mode == .move { move = chord } else { resize = chord }
        defaults.set(Int(chord.rawValue), forKey: mode == .move ? "move" : "resize")
        shortcutFeedback = nil
        didChange?()
    }

    func setStatus(_ status: MonitoringStatus) {
        if self.status != status { self.status = status }
    }
}
