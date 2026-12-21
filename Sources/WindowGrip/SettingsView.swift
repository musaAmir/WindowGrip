import AppKit
import SwiftUI

enum SettingsPage: String, CaseIterable, Identifiable {
    case general, shortcuts, snapZones, about

    var id: Self { self }

    var title: String {
        switch self {
        case .general: "General"
        case .shortcuts: "Shortcuts"
        case .snapZones: "Snap Zones"
        case .about: "About"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape.fill"
        case .shortcuts: "command"
        case .snapZones: "rectangle.split.2x2.fill"
        case .about: "info"
        }
    }

    var tint: Color {
        switch self {
        case .general: .gray
        case .shortcuts: .blue
        case .snapZones: .teal
        case .about: .indigo
        }
    }
}

// Lets the app open the window on a particular page.
final class SettingsRouter: ObservableObject {
    @Published var page: SettingsPage
    @Published var showFeedback = false

    init(page: SettingsPage = .general) {
        self.page = page
    }
}

struct SettingsView: View {
    @ObservedObject var settings: SettingsModel
    @ObservedObject var loginItem: LoginItem
    @ObservedObject var updates: UpdateController
    @ObservedObject var router: SettingsRouter
    let requestAccessibility: () -> Void

    init(settings: SettingsModel, loginItem: LoginItem, updates: UpdateController,
         router: SettingsRouter = SettingsRouter(), requestAccessibility: @escaping () -> Void) {
        self.settings = settings
        self.loginItem = loginItem
        self.updates = updates
        self.router = router
        self.requestAccessibility = requestAccessibility
    }

    var body: some View {
        NavigationSplitView {
            List(SettingsPage.allCases, selection: Binding(
                get: { router.page }, set: { if let page = $0 { router.page = page } }
            )) { page in
                HStack(spacing: 10) {
                    SettingsIcon(symbol: page.symbol, tint: page.tint, size: 19)
                    Text(page.title).font(.system(size: 14))
                }
                .padding(.vertical, 3)
                .tag(page)
            }
            .listStyle(.sidebar)
            .contentMargins(.top, 10, for: .scrollContent)
            .frame(minWidth: 182)
            .navigationSplitViewColumnWidth(min: 182, ideal: 196, max: 230)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            Group {
                switch router.page {
                case .general: general
                case .shortcuts: ShortcutSettings(settings: settings)
                case .snapZones: snapZones
                case .about: about
                }
            }
            .navigationTitle(router.page.title)
        }
        .sheet(isPresented: $router.showFeedback) {
            if let channels = FeedbackChannels.current {
                FeedbackView(channels: channels)
            }
        }
    }

    // MARK: General

    private var general: some View {
        SettingsPageLayout {
            SettingsGroup {
                StatusRow(status: settings.status, paused: $settings.paused, requestAccessibility: requestAccessibility)
            }
            SettingsGroup("Startup") {
                Toggle(isOn: Binding(get: { loginItem.isEnabled }, set: { loginItem.set($0) })) {
                    SettingsLabel("Open at login", "Start WindowGrip automatically when you log in.")
                }
                if loginItem.status == .requiresApproval {
                    LabeledContent {
                        Button("Open Login Items", action: loginItem.openSystemSettings)
                    } label: {
                        Text("Approve WindowGrip in Login Items to finish turning this on.")
                            .foregroundStyle(.secondary)
                    }
                } else if let error = loginItem.error {
                    Text("Couldn’t change this: \(error)").foregroundStyle(.secondary)
                }
            }
            SettingsGroup("Updates") {
                Toggle(isOn: Binding(
                    get: { updates.automaticallyChecksForUpdates },
                    set: { updates.setAutomaticallyChecksForUpdates($0) }
                )) {
                    SettingsLabel("Check for updates automatically", "Once a day. WindowGrip asks before installing anything.")
                }
                .disabled(updates.startupError != nil)
                Divider()
                HStack {
                    Text("Version \(Self.version)")
                    Spacer()
                    Button("Check Now", action: updates.checkForUpdates)
                        .disabled(!updates.canCheckForUpdates)
                }
            }
        }
    }

    // MARK: Snap zones

    @State private var selectedEdge: SnapEdge = .top

    private var snapZones: some View {
        SettingsPageLayout {
            SettingsGroup {
                Toggle(isOn: $settings.snapping) {
                    SettingsLabel("Snap at screen edges", "Move a window to an edge or corner and let go to snap it into place.")
                }
            }
            if settings.snapping {
                VStack(alignment: .leading, spacing: 10) {
                    SettingsGroup("Edges and corners") {
                        ZoneMap(zones: settings.zones, selected: $selectedEdge)
                            .frame(height: 200)
                            .padding(.vertical, 6)
                        Divider()
                        zoneEditor(selectedEdge)
                    }
                    HStack {
                        Text("Choose an edge or corner to edit its layouts.")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Restore Defaults") { settings.resetZones() }
                            .disabled(settings.zones == .standard)
                    }
                }
                SettingsGroup("Behavior") {
                    sliderRow("Snap distance", value: $settings.snapDistance, range: SettingsModel.snapDistanceRange,
                              step: nil, display: "\(Int(settings.snapDistanceValue)) pt",
                              detail: "Choose 4–300 points. A higher value shows the preview farther from the edge.")
                    Divider()
                    sliderRow("Center size", value: Binding(
                        get: { settings.zones.centerScale }, set: { settings.setCenterScale($0) }
                    ), range: SnapZones.centerScaleRange, step: 0.05,
                              display: "\(Int((settings.zones.centerFraction * 100).rounded()))%",
                              detail: "How much of the display a window covers when it snaps to Center.")
                    Divider()
                    Toggle(isOn: $settings.snapBetweenDisplays) {
                        SettingsLabel("Snap at edges between displays", "Treat sides shared with another display like outer edges.")
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func zoneEditor(_ edge: SnapEdge) -> some View {
        let zone = settings.zones[edge]
        Toggle(isOn: Binding(get: { settings.zones[edge].enabled }, set: { settings.setZone(edge, enabled: $0) })) {
            Text("Snap at the \(edge.title.lowercased())").frame(maxWidth: .infinity, alignment: .leading)
        }
        Divider()
        HStack {
            SettingsLabel("Quick snap", "Applied when you let go right away.")
            Picker(selection: Binding(get: { settings.zones[edge].layout }, set: { settings.setZone(edge, layout: $0) })) {
                Text("None").tag(SnapLayout?.none)
                Divider()
                ForEach(SnapLayout.allCases, id: \.self) { Text($0.title).tag(SnapLayout?.some($0)) }
            } label: {
                Text("Quick snap")
            }
            .labelsHidden()
            .fixedSize()
        }
        .disabled(!zone.enabled)
        Divider()
        VStack(alignment: .leading, spacing: 8) {
            Text("Layouts in the picker")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 102), spacing: 8)], spacing: 8) {
                ForEach(SnapLayout.allCases, id: \.self) { layout in
                    LayoutChip(layout: layout, isOn: zone.picker.contains(layout),
                               isQuickSnap: zone.layout == layout) {
                        settings.setZone(edge, offers: layout, !zone.picker.contains(layout))
                    }
                }
            }
        }
        .padding(.vertical, 4)
        .disabled(!zone.enabled)
        .opacity(zone.enabled ? 1 : 0.5)
    }

    private func sliderRow(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double?,
                           display: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text(display).monospacedDigit().foregroundStyle(.secondary)
            }
            if let step {
                Slider(value: value, in: range, step: step) { Text(title) }
                    .labelsHidden()
            } else {
                // A native stepped slider would draw hundreds of tick marks.
                Slider(value: Binding(get: { value.wrappedValue }, set: { value.wrappedValue = $0.rounded() }),
                       in: range) { Text(title) }
                    .labelsHidden()
            }
            Text(detail)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 2)
    }

    // MARK: About

    private var about: some View {
        VStack(spacing: 14) {
            Spacer(minLength: 20)
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 112, height: 112)
                .accessibilityHidden(true)
            VStack(spacing: 4) {
                Text("WindowGrip").font(.system(size: 26, weight: .semibold))
                Text("Version \(Self.version)").foregroundStyle(.secondary)
            }
            Text("Move, resize and snap windows from anywhere inside them.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            HStack(spacing: 10) {
                Button("Check for Updates…", action: updates.checkForUpdates)
                    .disabled(!updates.canCheckForUpdates)
                if FeedbackChannels.current != nil {
                    Button("Send Feedback…") { router.showFeedback = true }
                }
                Link("Website", destination: URL(string: "https://windowgrip.vercel.app")!)
                    .buttonStyle(.bordered)
            }
            .padding(.top, 4)
            Spacer(minLength: 20)
            Text(Bundle.main.object(forInfoDictionaryKey: "NSHumanReadableCopyright") as? String ?? "")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .padding(.bottom, 18)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 30)
    }

    static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String
        return build.map { "\(short) (\($0))" } ?? short
    }
}

// The Shortcuts page. Also rendered on its own for the website.
struct ShortcutSettings: View {
    @ObservedObject var settings: SettingsModel

    var body: some View {
        SettingsPageLayout {
            VStack(alignment: .leading, spacing: 10) {
                SettingsGroup("Window shortcuts") {
                    gesture("Move", icon: "arrow.up.and.down.and.arrow.left.and.right", mode: .move,
                            detail: "Hold the keys and move the pointer anywhere inside a window.")
                    Divider()
                    gesture("Resize", icon: "arrow.up.left.and.arrow.down.right", mode: .resize,
                            detail: "Start near an edge or corner, or in the middle to resize from the bottom right.")
                }
                Text(settings.shortcutFeedback ?? "Choose a different key combination for each gesture.")
                    .foregroundStyle(settings.shortcutFeedback == nil ? Color.secondary : Color.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }

            SettingsGroup("Behavior") {
                Toggle(isOn: $settings.raiseWindow) {
                    SettingsLabel("Bring the window forward", "Show it above other windows when you move or resize it.")
                }
            }
        }
    }

    private func gesture(_ title: String, icon: String, mode: GestureMode, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                Text(title).font(.title3.weight(.semibold))
                Spacer()
                Text(ModifierKey.symbols(for: settings.chord(for: mode)))
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }

            HStack(spacing: 8) {
                ForEach(ModifierKey.allCases, id: \.self) { key in
                    Toggle(isOn: Binding(
                        get: { settings.chord(for: mode).contains(key.flag) },
                        set: { on in
                            if on != settings.chord(for: mode).contains(key.flag) {
                                settings.toggle(key, for: mode)
                            }
                        }
                    )) {
                        HStack(spacing: 5) {
                            if key != .function { Text(key.symbol).font(.system(size: 15)) }
                            Text(key.rawValue)
                        }
                        .frame(minWidth: key == .command ? 82 : nil, maxWidth: key == .function ? 44 : .infinity)
                        .lineLimit(1)
                    }
                    .toggleStyle(.button)
                    .controlSize(.large)
                    .accessibilityLabel("\(title) \(key.rawValue)")
                }
            }

            Text(detail)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 3)
    }
}

// A rounded square with a white symbol, as in System Settings.
struct SettingsIcon: View {
    let symbol: String
    let tint: Color
    var size: CGFloat = 20

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.52, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(tint.gradient, in: RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
            .accessibilityHidden(true)
    }
}

private struct StatusRow: View {
    let status: SettingsModel.MonitoringStatus
    @Binding var paused: Bool
    let requestAccessibility: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(status.tint.gradient, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(headline).font(.title3.weight(.semibold))
                Text(detail)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            switch status {
            case .needsAccessibility, .unavailable:
                Button("Open Accessibility", action: requestAccessibility)
                    .buttonStyle(.borderedProminent)
            case .active, .paused:
                Toggle("Gestures on", isOn: Binding(get: { !paused }, set: { paused = !$0 }))
                    .labelsHidden()
                    .toggleStyle(.switch)
            }
        }
        .padding(.vertical, 4)
    }

    private var symbol: String {
        switch status {
        case .active: "checkmark"
        case .paused: "pause.fill"
        case .needsAccessibility: "hand.raised.fill"
        case .unavailable: "exclamationmark"
        }
    }

    private var headline: String {
        switch status {
        case .active: "WindowGrip is on"
        case .paused: "WindowGrip is paused"
        case .needsAccessibility: "Allow Accessibility"
        case .unavailable: "Gesture monitoring is unavailable"
        }
    }

    private var detail: String {
        switch status {
        case .active: "Hold a shortcut over any window to move or resize it."
        case .paused: "Shortcuts are ignored until you turn WindowGrip back on."
        case .needsAccessibility: "Turn on WindowGrip in System Settings so it can move other apps’ windows."
        case .unavailable: "Check WindowGrip’s Accessibility access. If it’s on, quit and reopen the app."
        }
    }
}

// A display drawing whose edges and corners can be clicked to pick a zone.
private struct ZoneMap: View {
    let zones: SnapZones
    @Binding var selected: SnapEdge

    var body: some View {
        GeometryReader { proxy in
            let width = min(proxy.size.width, proxy.size.height * 1.6)
            let screen = CGRect(x: (proxy.size.width - width) / 2, y: 0, width: width, height: proxy.size.height)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
                    .frame(width: screen.width, height: screen.height)
                    .offset(x: screen.minX)

                VStack(spacing: 6) {
                    LayoutGlyph(layout: zones[selected].layout ?? .fill)
                        .frame(width: 54, height: 36)
                        .foregroundStyle(zones[selected].layout == nil ? Color.secondary.opacity(0.4) : Color.accentColor)
                    Text(selected.title).font(.headline)
                    Text(summary(selected)).font(.callout).foregroundStyle(.secondary)
                }
                .frame(width: screen.width, height: screen.height)
                .offset(x: screen.minX)
                .allowsHitTesting(false)

                ForEach(SnapEdge.allCases, id: \.self) { edge in
                    let frame = Self.frame(for: edge, in: screen)
                    ZoneButton(isSelected: edge == selected, isActive: zones[edge].isActive,
                               title: edge.title) { selected = edge }
                        .frame(width: frame.width, height: frame.height)
                        .offset(x: frame.minX, y: frame.minY)
                }
            }
        }
    }

    private func summary(_ edge: SnapEdge) -> String {
        let zone = zones[edge]
        guard zone.enabled else { return "Off" }
        let count = zone.picker.count
        let picker = count == 0 ? "no picker" : count == 1 ? "1 layout" : "\(count) layouts"
        return "\(zone.layout?.title ?? "No quick snap") · \(picker)"
    }

    private static func frame(for edge: SnapEdge, in screen: CGRect) -> CGRect {
        let inset: CGFloat = 6
        let area = screen.insetBy(dx: inset, dy: inset)
        let corner: CGFloat = 46
        let band: CGFloat = 26
        let gap: CGFloat = 4
        let midWidth = area.width - 2 * (corner + gap)
        let midHeight = area.height - 2 * (corner + gap)
        switch edge {
        case .topLeft: return CGRect(x: area.minX, y: area.minY, width: corner, height: corner)
        case .topRight: return CGRect(x: area.maxX - corner, y: area.minY, width: corner, height: corner)
        case .bottomLeft: return CGRect(x: area.minX, y: area.maxY - corner, width: corner, height: corner)
        case .bottomRight: return CGRect(x: area.maxX - corner, y: area.maxY - corner, width: corner, height: corner)
        case .top: return CGRect(x: area.minX + corner + gap, y: area.minY, width: midWidth, height: band)
        case .bottom: return CGRect(x: area.minX + corner + gap, y: area.maxY - band, width: midWidth, height: band)
        case .left: return CGRect(x: area.minX, y: area.minY + corner + gap, width: band, height: midHeight)
        case .right: return CGRect(x: area.maxX - band, y: area.minY + corner + gap, width: band, height: midHeight)
        }
    }
}

private struct ZoneButton: View {
    let isSelected: Bool
    let isActive: Bool
    let title: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(fill)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .help(title)
    }

    private var fill: Color {
        if isSelected { return Color.accentColor.opacity(0.55) }
        if isActive { return Color.accentColor.opacity(hovering ? 0.32 : 0.2) }
        return Color.primary.opacity(hovering ? 0.12 : 0.06)
    }
}

// A layout tile that adds or removes the layout from a zone's picker.
private struct LayoutChip: View {
    let layout: SnapLayout
    let isOn: Bool
    let isQuickSnap: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                LayoutGlyph(layout: layout)
                    .frame(width: 30, height: 20)
                    .foregroundStyle(isOn ? Color.accentColor : Color.secondary)
                Text(layout.title)
                    .font(.callout)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .frame(minHeight: 30)
                    .foregroundStyle(isOn ? .primary : .secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .padding(.horizontal, 4)
            .background(isOn ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.04),
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(alignment: .topTrailing) {
                if isQuickSnap {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(Color.accentColor)
                        .padding(5)
                        .help("Quick snap")
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(layout.title)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
