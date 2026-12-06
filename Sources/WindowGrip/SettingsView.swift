import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: SettingsModel
    let requestAccessibility: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                if settings.status == .needsAccessibility || settings.status == .unavailable { permission }
                shortcuts
                snapping
            }
            .padding(26)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var header: some View {
        HStack(spacing: 13) {
            Image(systemName: "macwindow.on.rectangle")
                .font(.system(size: 21, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 46, height: 46)
                .background(.teal.gradient, in: RoundedRectangle(cornerRadius: 12))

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
            Text("Window behavior")
                .font(.headline)

            VStack(alignment: .leading, spacing: 12) {
                toggle(
                    "Snap at display edges",
                    detail: "Move to the top to fill, a side for half, or a corner for a quarter. Release the shortcut to snap.",
                    value: $settings.snapping
                )
                distance
                    .disabled(!settings.snapping)
                toggle(
                    "Snap at edges between displays",
                    detail: "Treat sides shared with another display like outer edges. Turn off to move windows across displays without a preview.",
                    value: $settings.snapBetweenDisplays
                )
                .disabled(!settings.snapping)
                toggle(
                    "Show alternate layouts",
                    detail: "Show a picker at the edge. Slide along the edge or over a layout to choose it.",
                    value: $settings.layoutPicker
                )
                .disabled(!settings.snapping)
                toggle(
                    "Bring the window forward",
                    detail: "Raise the window when you start moving or resizing it.",
                    value: $settings.raiseWindow
                )
                Divider()
                toggle(
                    "Pause WindowGrip",
                    detail: "Stop watching for shortcuts until you turn this off. Also available from the menu bar.",
                    value: $settings.paused
                )
            }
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
        }
        .toggleStyle(.switch)
        .controlSize(.small)
    }
}
