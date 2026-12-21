import AppKit
import ApplicationServices
import Combine
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = SettingsModel()
    private let loginItem = LoginItem()
    private let updates = UpdateController()
    private let router = SettingsRouter()
    private lazy var input = InputController(settings: settings)
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private let panel = NSPopover()
    private var statusObserver: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        self.statusItem = statusItem
        statusItem.button?.image = NSImage(systemSymbolName: "macwindow.on.rectangle", accessibilityDescription: "WindowGrip")
        statusItem.button?.target = self
        statusItem.button?.action = #selector(togglePanel)

        let content = MenuPanel(
            settings: settings, loginItem: loginItem, updates: updates,
            openSettings: { [weak self] in self?.showSettings() },
            requestAccessibility: { [weak self] in self?.requestAccessibility() },
            openFeedback: { [weak self] in
                self?.showSettings(page: .about)
                self?.router.showFeedback = true
            }
        )
        let host = NSHostingController(rootView: content)
        host.sizingOptions = .preferredContentSize
        panel.contentViewController = host
        panel.behavior = .transient
        panel.animates = true

        // The icon dims while gestures are off.
        statusObserver = settings.$status.combineLatest(settings.$paused).sink { [weak self] status, paused in
            DispatchQueue.main.async {
                self?.statusItem?.button?.appearsDisabled = status != .active || paused
                self?.statusItem?.button?.toolTip = "WindowGrip – \(status.title)"
            }
        }
        input.start()
        updates.start()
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

    @objc private func togglePanel() {
        guard let button = statusItem?.button else { return }
        if panel.isShown {
            panel.performClose(nil)
        } else {
            // The user may have changed Login Items in System Settings meanwhile.
            loginItem.refresh()
            NSApp.activate()
            panel.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }

    private func showSettings(page: SettingsPage? = nil) {
        panel.performClose(nil)
        if let page { router.page = page }
        if settingsWindow == nil {
            let view = SettingsView(settings: settings, loginItem: loginItem, updates: updates, router: router) { [weak self] in
                self?.requestAccessibility()
            }

            let window = NSWindow(
                contentRect: CGRect(x: 0, y: 0, width: 824, height: 570),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered, defer: false
            )
            window.title = "WindowGrip Settings"
            window.toolbarStyle = .unified
            window.isReleasedWhenClosed = false
            let host = NSHostingController(rootView: view)
            host.sizingOptions = []
            window.contentViewController = host
            window.setContentSize(NSSize(width: 824, height: 570))
            window.contentMinSize = NSSize(width: 730, height: 490)
            window.center()
            window.setFrameAutosaveName("WindowGripSettings.v3")
            settingsWindow = window
        }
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
