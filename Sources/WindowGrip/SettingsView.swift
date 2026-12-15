import AppKit
import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: SettingsModel
    @ObservedObject var loginItem: LoginItem
    @ObservedObject var updates: UpdateController
    let requestAccessibility: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                if settings.status == .needsAccessibility || settings.status == .unavailable { permission }
                shortcuts
                snapping
                zones
            }
            .padding(26)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var header: some View {
        HStack(spacing: 13) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 52, height: 52)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("WindowGrip")
                    .font(.system(size: 24, weight: .semibold))
                Text("Move, resize, and snap windows from anywhere inside them.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
    }

    private var permission: some View {
        let needsAccessibility = settings.status == .needsAccessibility
        return HStack(alignment: .center, spacing: 12) {
            Image(systemName: needsAccessibility ? "accessibility" : "keyboard.badge.exclamationmark")
                .font(.title2)
                .foregroundStyle(.teal)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(needsAccessibility ? "Allow Accessibility" : "Gesture monitoring is unavailable")
                    .font(.headline)
                Text(needsAccessibility
                     ? "Turn on WindowGrip in System Settings so it can move and resize other apps’ windows."
                     : "Check WindowGrip’s Accessibility access. If it’s already enabled, quit and reopen the app.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 4)
            Button("Open Settings", action: requestAccessibility)
        }
        .padding(12)
        .background(Color.teal.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
    }

    private var shortcuts: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Window shortcuts")
                .font(.headline)
            Text("Point at a window, hold a shortcut, then move your pointer.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            VStack(spacing: 0) {
                shortcutRow("Move", icon: "arrow.up.and.down.and.arrow.left.and.right", mode: .move)
                Divider().padding(.leading, 14)
                shortcutRow("Resize", icon: "arrow.down.right.and.arrow.up.left", mode: .resize)
            }
            .background(cardBackground, in: RoundedRectangle(cornerRadius: 10))
            if let feedback = settings.shortcutFeedback {
                Text(feedback)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func shortcutRow(_ title: String, icon: String, mode: GestureMode) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.teal)
                .frame(width: 19)
                .accessibilityHidden(true)
            Text(title)
                .fontWeight(.medium)
            Spacer(minLength: 6)

            ForEach(ModifierKey.allCases, id: \.self) { key in
                let selected = settings.chord(for: mode).contains(key.flag)
                Button {
                    settings.toggle(key, for: mode)
                } label: {
                    Text(key.symbol)
                        .font(.system(size: 13, weight: selected ? .semibold : .regular))
                        .frame(width: 29, height: 26)
                        .foregroundStyle(selected ? .white : .secondary)
                        .background(selected ? Color.teal : Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(title) \(key.rawValue)")
                .accessibilityAddTraits(selected ? .isSelected : [])
                .help(key.rawValue)
            }
        }
        .padding(11)
    }

    private var snapping: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("General")
                .font(.headline)

            VStack(alignment: .leading, spacing: 12) {
                toggle(
                    "Open at login",
                    detail: "Start WindowGrip automatically when you log in.",
                    value: Binding(get: { loginItem.isEnabled }, set: { loginItem.set($0) })
                )
                if loginItem.status == .requiresApproval {
                    loginNote("Approve WindowGrip in Login Items to finish turning this on.", button: "Open Login Items")
                } else if let error = loginItem.error {
                    loginNote("Couldn’t change this: \(error)", button: nil)
                }
                toggle(
                    "Check for updates automatically",
                    detail: "Look for a new version once a day. WindowGrip asks before installing anything.",
                    value: Binding(
                        get: { updates.automaticallyChecksForUpdates },
                        set: { updates.setAutomaticallyChecksForUpdates($0) }
                    )
                )
                .disabled(updates.startupError != nil)
                toggle(
                    "Bring the window forward",
                    detail: "Raise the window when you start moving or resizing it.",
                    value: $settings.raiseWindow
                )
                toggle(
                    "Pause WindowGrip",
                    detail: "Stop watching for shortcuts until you turn this off. Also available from the menu bar.",
                    value: $settings.paused
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(cardBackground, in: RoundedRectangle(cornerRadius: 10))
        }
    }

    private var distance: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text("Snap distance")
                    .fontWeight(.medium)
                Spacer()
                Text("\(Int(settings.snapDistanceValue)) pt")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Slider(value: $settings.snapDistance, in: SettingsModel.snapDistanceRange, step: 2) {
                Text("Snap distance")
            } minimumValueLabel: {
                Text("Edge").font(.caption2)
            } maximumValueLabel: {
                Text("Far").font(.caption2)
            }
            .labelsHidden()
            .controlSize(.small)
            Text("How close to an edge the pointer needs to be before the preview appears.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private static let edges: [SnapEdge] = [.top, .bottom, .left, .right]
    private static let corners: [SnapEdge] = [.topLeft, .topRight, .bottomLeft, .bottomRight]

    private var zones: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Snap zones")
                .font(.headline)

            VStack(alignment: .leading, spacing: 12) {
                toggle(
                    "Snap at screen edges",
                    detail: "Drag a window to an edge or corner to snap it into place. Optional; moving and resizing work either way.",
                    value: $settings.snapping
                )
                if settings.snapping {
                    Divider()
                    distance
                    toggle(
                        "Snap at edges between displays",
                        detail: "Treat sides shared with another display like outer edges. Turn off to move windows across displays without a preview.",
                        value: $settings.snapBetweenDisplays
                    )
                    centerSize
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(cardBackground, in: RoundedRectangle(cornerRadius: 10))

            if settings.snapping {
                HStack(alignment: .firstTextBaseline) {
                    Text("Choose the layouts each edge and corner offers, and which one is selected when you arrive. Any of them can be left empty.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 12)
                    Button("Restore Defaults") { settings.resetZones() }
                        .controlSize(.small)
                        .disabled(settings.zones == .standard)
                }
                .padding(.top, 4)

                VStack(spacing: 0) {
                    ForEach(Self.edges, id: \.self) { zoneRow($0) }
                    Divider().padding(.vertical, 4)
                    ForEach(Self.corners, id: \.self) { zoneRow($0) }
                }
                .padding(.vertical, 6)
                .background(cardBackground, in: RoundedRectangle(cornerRadius: 10))
            }
        }
    }

    private var centerSize: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text("Center size")
                    .fontWeight(.medium)
                Spacer()
                Text("\(Int((settings.zones.centerFraction * 100).rounded()))%")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Slider(
                value: Binding(get: { settings.zones.centerScale }, set: { settings.setCenterScale($0) }),
                in: SnapZones.centerScaleRange, step: 0.05
            ) {
                Text("Center size")
            }
            .labelsHidden()
            .controlSize(.small)
            Text("How much of the display a window covers when it snaps to Center.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func zoneRow(_ edge: SnapEdge) -> some View {
        let zone = settings.zones[edge]
        let offered = zone.picker
        return HStack(spacing: 10) {
            ZoneGlyph(edge: edge)
                .frame(width: 26, height: 18)
                .foregroundStyle(zone.isActive ? Color.primary : Color.secondary.opacity(0.5))
                .accessibilityHidden(true)
            Text(edge.title)
                .fontWeight(.medium)
                .foregroundStyle(zone.isActive ? .primary : .secondary)
            Spacer(minLength: 6)

            Picker("Quick snap", selection: Binding(
                get: { settings.zones[edge].layout },
                set: { settings.setZone(edge, layout: $0) }
            )) {
                Text("None").tag(SnapLayout?.none)
                Divider()
                ForEach(SnapLayout.allCases, id: \.self) { Text($0.title).tag(SnapLayout?.some($0)) }
            }
            .labelsHidden()
            .frame(width: 162)
            .disabled(!zone.enabled)
            .help("The layout selected when the picker opens, applied if you release right away. Choosing one adds it to the picker.")

            Menu {
                Section("Layouts in this picker") {
                    ForEach(SnapLayout.allCases, id: \.self) { layout in
                        Toggle(layout.title, isOn: Binding(
                            get: { offered.contains(layout) },
                            set: { settings.setZone(edge, offers: layout, $0) }
                        ))
                    }
                }
            } label: {
                Text(offered.isEmpty ? "No picker" : offered.count == 1 ? "1 layout" : "\(offered.count) layouts")
            }
            .fixedSize()
            .frame(width: 96, alignment: .leading)
            .disabled(!zone.enabled)
            .help("Layouts shown in the picker at the \(edge.title.lowercased())")

            Toggle("Snap at the \(edge.title.lowercased())", isOn: Binding(
                get: { settings.zones[edge].enabled },
                set: { settings.setZone(edge, enabled: $0) }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.mini)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
    }

    private func loginNote(_ text: String, button: String?) -> some View {
        HStack(spacing: 8) {
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            if let button {
                Button(button, action: loginItem.openSystemSettings)
                    .controlSize(.small)
            }
        }
    }

    private var cardBackground: Color {
        Color.primary.opacity(0.045)
    }

    private func toggle(_ title: String, detail: String, value: Binding<Bool>) -> some View {
        Toggle(isOn: value) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .fontWeight(.medium)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        .controlSize(.small)
    }
}

// A small display outline with the zone filled in.
private struct ZoneGlyph: View {
    let edge: SnapEdge

    var body: some View {
        Canvas { context, size in
            let bounds = CGRect(origin: .zero, size: size).insetBy(dx: 0.75, dy: 0.75)
            context.stroke(Path(roundedRect: bounds, cornerRadius: 3), with: .foreground, lineWidth: 1.5)
            let inner = bounds.insetBy(dx: 2.5, dy: 2.5)
            let band: CGFloat = 3
            let corner = CGSize(width: inner.width * 0.32, height: inner.height * 0.42)
            let zone: CGRect
            switch edge {
            case .top: zone = CGRect(x: inner.minX, y: inner.minY, width: inner.width, height: band)
            case .bottom: zone = CGRect(x: inner.minX, y: inner.maxY - band, width: inner.width, height: band)
            case .left: zone = CGRect(x: inner.minX, y: inner.minY, width: band, height: inner.height)
            case .right: zone = CGRect(x: inner.maxX - band, y: inner.minY, width: band, height: inner.height)
            case .topLeft: zone = CGRect(origin: inner.origin, size: corner)
            case .topRight: zone = CGRect(x: inner.maxX - corner.width, y: inner.minY, width: corner.width, height: corner.height)
            case .bottomLeft: zone = CGRect(x: inner.minX, y: inner.maxY - corner.height, width: corner.width, height: corner.height)
            case .bottomRight:
                zone = CGRect(x: inner.maxX - corner.width, y: inner.maxY - corner.height, width: corner.width, height: corner.height)
            }
            context.fill(Path(roundedRect: zone, cornerRadius: 1), with: .foreground)
        }
    }
}
