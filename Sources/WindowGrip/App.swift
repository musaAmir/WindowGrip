import AppKit
import ApplicationServices
import Combine
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = SettingsModel()
    private let loginItem = LoginItem()
    private let updates = UpdateController()
    private lazy var input = InputController(settings: settings)
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private var statusObserver: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        self.statusItem = statusItem
        statusItem.button?.image = NSImage(systemSymbolName: "macwindow.on.rectangle", accessibilityDescription: "WindowGrip")
        statusItem.button?.toolTip = "WindowGrip"
        statusItem.menu = NSMenu()
        statusObserver = settings.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.updateStatusMenu() }
        }
        input.start()
        updates.start()
        updateStatusMenu()
        if !AXIsProcessTrusted() { showSettings() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        input.stop()
        WindowGesture.afterPendingWrites { sender.reply(toApplicationShouldTerminate: true) }
        return .terminateLater
    }

    private func updateStatusMenu() {
        guard let menu = statusItem?.menu else { return }
        menu.removeAllItems()

        let title: String
        switch settings.status {
        case .active: title = "WindowGrip is active"
        case .paused: title = "WindowGrip is paused"
        case .needsAccessibility: title = "Accessibility access required"
        case .unavailable: title = "Gesture monitoring unavailable"
        }
        menu.addItem(withTitle: title, action: nil, keyEquivalent: "")
        menu.addItem(.separator())
        if settings.status == .active {
            menu.addItem(withTitle: "Move   \(ModifierKey.symbols(for: settings.move))", action: nil, keyEquivalent: "")
            menu.addItem(withTitle: "Resize   \(ModifierKey.symbols(for: settings.resize))", action: nil, keyEquivalent: "")
            menu.addItem(.separator())
        }
        menu.addItem(withTitle: "About WindowGrip", action: #selector(showAbout), keyEquivalent: "").target = self
        let check = menu.addItem(withTitle: "Check for Updates…", action: #selector(checkForUpdates), keyEquivalent: "")
        check.target = self
        check.isEnabled = updates.canCheckForUpdates
        let pause = menu.addItem(
            withTitle: settings.paused ? "Resume Gestures" : "Pause Gestures",
            action: #selector(togglePause), keyEquivalent: ""
        )
        pause.target = self
        menu.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit WindowGrip", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    @objc private func showAbout() {
        NSApp.activate()
        NSApp.orderFrontStandardAboutPanel(nil)
    }

    @objc private func checkForUpdates() {
        updates.checkForUpdates()
    }

    @objc private func togglePause() {
        settings.paused.toggle()
    }

    @objc private func showSettings() {
        if settingsWindow == nil {
            let view = SettingsView(settings: settings, loginItem: loginItem, updates: updates) { [weak self] in
                self?.requestAccessibility()
            }

            let window = NSWindow(
                contentRect: CGRect(x: 0, y: 0, width: 600, height: 620),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered, defer: false
            )
            window.title = "WindowGrip Settings"
            window.titleVisibility = .hidden
            window.isReleasedWhenClosed = false
            window.contentViewController = NSHostingController(rootView: view)
            window.setContentSize(NSSize(width: 600, height: 620))
            window.contentMinSize = NSSize(width: 560, height: 420)
            window.center()
            window.setFrameAutosaveName("WindowGripSettings")
            // A frame saved by an older, narrower version would clip the zone rows.
            if let size = window.contentView?.frame.size, size.width < window.contentMinSize.width {
                window.setContentSize(NSSize(width: 600, height: max(size.height, 620)))
            }
            settingsWindow = window
        }
        // The user may have changed Login Items in System Settings meanwhile.
        loginItem.refresh()
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    private func requestAccessibility() {
        let prompt = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(prompt)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        input.refresh()
    }
}

@main
struct WindowGrip {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
        withExtendedLifetime(delegate) {}
    }
}
