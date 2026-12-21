import AppKit
import SwiftUI

// The panel under the menu bar icon: status, both shortcuts and the everyday
// switches, so most changes never need the settings window.
struct MenuPanel: View {
    @ObservedObject var settings: SettingsModel
    @ObservedObject var loginItem: LoginItem
    @ObservedObject var updates: UpdateController
    let openSettings: () -> Void
    let requestAccessibility: () -> Void
    let openFeedback: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            if settings.status == .needsAccessibility || settings.status == .unavailable {
                accessBanner
            }
            group {
                shortcutRow("Move", icon: "arrow.up.and.down.and.arrow.left.and.right", mode: .move)
                shortcutRow("Resize", icon: "arrow.up.left.and.arrow.down.right", mode: .resize)
                if let feedback = settings.shortcutFeedback {
                    Text(feedback)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            group {
                switchRow("Snap zones", icon: "rectangle.split.2x2", isOn: $settings.snapping)
                switchRow("Bring window forward", icon: "square.stack.3d.up", isOn: $settings.raiseWindow)
                switchRow("Open at login", icon: "power", isOn: Binding(
                    get: { loginItem.isEnabled }, set: { loginItem.set($0) }
                ))
            }
            VStack(spacing: 0) {
                PanelButton(title: "Settings…", shortcut: "⌘,", action: openSettings)
                    .keyboardShortcut(",", modifiers: .command)
                if FeedbackChannels.current != nil {
                    PanelButton(title: "Send Feedback…", action: openFeedback)
                }
                PanelButton(title: "Check for Updates…", action: updates.checkForUpdates)
                    .disabled(!updates.canCheckForUpdates)
                PanelButton(title: "Quit WindowGrip", shortcut: "⌘Q") { NSApp.terminate(nil) }
                    .keyboardShortcut("q", modifiers: .command)
            }
        }
        .padding(12)
        .frame(width: 300)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 32, height: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text("WindowGrip").font(.headline)
                HStack(spacing: 5) {
                    Circle().fill(settings.status.tint).frame(width: 7, height: 7)
                    Text(settings.status.title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            Toggle("Gestures on", isOn: Binding(get: { !settings.paused }, set: { settings.paused = !$0 }))
                .labelsHidden()
                .toggleStyle(.switch)
                .disabled(settings.status == .needsAccessibility || settings.status == .unavailable)
                .help(settings.paused ? "Resume gestures" : "Pause gestures")
        }
        .padding(.horizontal, 4)
    }

    private var accessBanner: some View {
        Button(action: requestAccessibility) {
            HStack(spacing: 8) {
                Image(systemName: "hand.raised.fill")
                    .foregroundStyle(.orange)
                Text(settings.status == .needsAccessibility
                     ? "Allow Accessibility to start moving windows"
                     : "Check Accessibility, then reopen WindowGrip")
                    .font(.callout)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(10)
            .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func group<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 9) { content() }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func shortcutRow(_ title: String, icon: String, mode: GestureMode) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 18)
                .accessibilityHidden(true)
            Text(title)
            Spacer(minLength: 6)
            ChordEditor(settings: settings, mode: mode, title: title, compact: true)
        }
    }

    private func switchRow(_ title: String, icon: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 18)
                    .accessibilityHidden(true)
                Text(title)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        .controlSize(.mini)
    }
}

// A full-width row that highlights on hover, like a menu item.
private struct PanelButton: View {
    let title: String
    var shortcut: String?
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            HStack {
                Text(title)
                Spacer()
                if let shortcut {
                    Text(shortcut).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .foregroundStyle(isEnabled ? .primary : .tertiary)
            .background(hovering && isEnabled ? Color.primary.opacity(0.08) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

// One keycap per modifier; selected keys make up the chord.
struct ChordEditor: View {
    @ObservedObject var settings: SettingsModel
    let mode: GestureMode
    let title: String
    var compact = false

    var body: some View {
        HStack(spacing: compact ? 3 : 5) {
            ForEach(ModifierKey.allCases, id: \.self) { key in
                let selected = settings.chord(for: mode).contains(key.flag)
                Button {
                    settings.toggle(key, for: mode)
                } label: {
                    Text(key.symbol)
                        .font(.system(size: compact ? 12 : 13, weight: selected ? .semibold : .regular))
                        .frame(width: compact ? 26 : 32, height: compact ? 22 : 26)
                        .foregroundStyle(selected ? Color.white : Color.secondary)
                        .background(
                            RoundedRectangle(cornerRadius: compact ? 5 : 6, style: .continuous)
                                .fill(selected ? Color.accentColor : Color.primary.opacity(0.07))
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(title) \(key.rawValue)")
                .accessibilityAddTraits(selected ? .isSelected : [])
                .help(key.rawValue)
            }
        }
    }
}

extension SettingsModel.MonitoringStatus {
    var title: String {
        switch self {
        case .active: "Active"
        case .paused: "Paused"
        case .needsAccessibility: "Needs Accessibility access"
        case .unavailable: "Gesture monitoring unavailable"
        }
    }

    var tint: Color {
        switch self {
        case .active: .green
        case .paused: .orange
        case .needsAccessibility, .unavailable: .red
        }
    }
}
