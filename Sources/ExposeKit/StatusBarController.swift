import AppKit
import ExposeKitCore
import Sparkle
import SwiftUI

@MainActor
final class StatusBarController: NSObject {
    private let settings: SettingsStore
    private let loginItem: LoginItemController
    private let monitor: MissionControlMonitor
    private let updaterController: SPUStandardUpdaterController
    private let statusItem: NSStatusItem
    private var settingsWindow: NSWindow?

    init(
        settings: SettingsStore,
        loginItem: LoginItemController,
        monitor: MissionControlMonitor,
        updaterController: SPUStandardUpdaterController
    ) {
        self.settings = settings
        self.loginItem = loginItem
        self.monitor = monitor
        self.updaterController = updaterController
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()

        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "rectangle.3.group", accessibilityDescription: "ExposeKit")
                ?? NSImage(systemSymbolName: "square.grid.2x2", accessibilityDescription: "ExposeKit")
            image?.isTemplate = true
            button.image = image
            button.toolTip = "ExposeKit — window controls for Mission Control"
        }

        statusItem.menu = buildMenu()
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let refreshItem = NSMenuItem(title: "Refresh Mission Control State", action: #selector(refresh), keyEquivalent: "r")
        refreshItem.keyEquivalentModifierMask = [.command, .shift]
        refreshItem.target = self
        menu.addItem(refreshItem)

        let diagnosticsItem = NSMenuItem(title: "Copy Diagnostics", action: #selector(copyDiagnostics), keyEquivalent: "")
        diagnosticsItem.target = self
        menu.addItem(diagnosticsItem)

        menu.addItem(.separator())

        let updatesItem = NSMenuItem(title: "Check for Updates…", action: #selector(checkForUpdates), keyEquivalent: "")
        updatesItem.target = self
        menu.addItem(updatesItem)

        let aboutItem = NSMenuItem(title: "About ExposeKit", action: #selector(showAbout), keyEquivalent: "")
        aboutItem.target = self
        menu.addItem(aboutItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit ExposeKit", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        return menu
    }

    func showSettings() {
        openSettings()
    }

    @objc private func openSettings() {
        if settingsWindow == nil {
            let view = SettingsView(
                settings: settings,
                loginItem: loginItem,
                onRefresh: { [weak self] in
                    self?.monitor.refreshNow()
                },
                onCheckForUpdates: { [weak self] in
                    self?.checkForUpdates()
                }
            )
            let controller = NSHostingController(rootView: view)
            let window = NSWindow(contentViewController: controller)
            window.title = "ExposeKit Settings"
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }

        AppActivation.bringToFront()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func refresh() {
        monitor.refreshNow()
    }

    @objc private func copyDiagnostics() {
        let text = diagnosticsText()
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)

        AppActivation.bringToFront()
        let alert = NSAlert()
        alert.messageText = "Diagnostics copied"
        alert.informativeText = "A summary of ExposeKit's current Mission Control state is on the clipboard. Window titles are omitted."
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    private func diagnosticsText() -> String {
        var lines: [String] = []
        let raw = WindowDiscovery.rawWindows()
        let snapshot = monitor.windows.isEmpty ? monitor.lastSnapshotWindows : monitor.windows

        lines.append("ExposeKit \(AppInfo.version) (\(AppInfo.build))")
        lines.append("macOS: \(ProcessInfo.processInfo.operatingSystemVersionString)")
        lines.append("Accessibility trusted: \(Permissions.isAccessibilityTrusted)")
        lines.append("Input Monitoring granted: \(Permissions.isInputMonitoringGranted)")
        lines.append("Event tap running: \(monitor.isEventTapRunning)")
        lines.append("Mission Control open: \(monitor.isMissionControlOpen)")
        lines.append("Thumbnails captured (live): \(monitor.windows.count)")
        if let lastSnapshotAt = monitor.lastSnapshotAt {
            let timestamp = ISO8601DateFormatter().string(from: lastSnapshotAt)
            lines.append("Last Mission Control snapshot: \(timestamp) (\(monitor.lastSnapshotWindows.count) thumbnails)")
        }
        lines.append("Grouping enabled: \(MissionControlDetector.groupingEnabled())")
        lines.append("System app icons visible: \(MissionControlDetector.hasSystemAppIcons(raw))")
        lines.append("")
        lines.append("WindowManager windows (live):")
        for window in raw where window.ownerName == "WindowManager" {
            lines.append("  layer=\(window.layer) name=\(window.name) bounds=\(window.bounds)")
        }
        lines.append("")
        lines.append("Captured thumbnails (titles omitted):")
        for window in snapshot {
            lines.append(
                "  id=\(window.id) pid=\(window.pid) app=\(window.appName) " +
                "bundle=\(window.bundleIdentifier ?? "-") titleChars=\(window.title.count) frame=\(window.frame)"
            )
        }
        return lines.joined(separator: "\n")
    }

    @objc private func checkForUpdates() {
        updaterController.checkForUpdates(nil)
    }

    @objc private func showAbout() {
        let credits = NSAttributedString(
            string: "An open-source, clean-room reimplementation of the Mission Control window controls idea. Not affiliated with Fadel.io or Mission Control Plus.",
            attributes: [
                .font: NSFont.systemFont(ofSize: 11),
                .foregroundColor: NSColor.secondaryLabelColor,
            ]
        )
        AppActivation.bringToFront()
        NSApp.orderFrontStandardAboutPanel(options: [
            .applicationName: AppInfo.name,
            .applicationVersion: AppInfo.version,
            .version: AppInfo.build,
            .credits: credits,
        ])
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
