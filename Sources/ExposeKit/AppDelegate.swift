import AppKit
import ExposeKitCore
import Sparkle

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = SettingsStore()
    private let loginItem = LoginItemController()
    private let closeButtonOverlay = CloseButtonOverlayController()
    private let appIconOverlay = AppIconOverlayController()
    private var updaterController: SPUStandardUpdaterController!
    private var monitor: MissionControlMonitor!
    private var statusBar: StatusBarController!
    private var onboardingWindow: OnboardingWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        if SingleInstance.enforce() {
            NSApp.terminate(nil)
            return
        }

        updaterController = SPUStandardUpdaterController(
            startingUpdater: true,
            updaterDelegate: nil,
            userDriverDelegate: nil
        )
        monitor = MissionControlMonitor(
            settings: settings,
            closeButtonOverlay: closeButtonOverlay,
            appIconOverlay: appIconOverlay
        )
        statusBar = StatusBarController(
            settings: settings,
            loginItem: loginItem,
            monitor: monitor,
            updaterController: updaterController
        )

        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(handleShowSettingsRequest(_:)),
            name: .exposeKitShowSettings,
            object: nil
        )

        // The monitor is safe to run without Accessibility access: it idles at a
        // slow poll and starts working as soon as the permission is granted.
        monitor.start()

        if !Permissions.isAccessibilityTrusted || !settings.hasCompletedOnboarding {
            showOnboarding()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        DistributedNotificationCenter.default().removeObserver(self)
        monitor?.stop()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        monitor?.refreshNow()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            statusBar.showSettings()
        }
        return true
    }

    @objc private func handleShowSettingsRequest(_ notification: Notification) {
        statusBar.showSettings()
    }

    private func showOnboarding() {
        guard onboardingWindow == nil else {
            return
        }
        let controller = OnboardingWindowController()
        onboardingWindow = controller
        controller.show(settings: settings, loginItem: loginItem) { [weak self] in
            self?.monitor.refreshNow()
            Task { @MainActor [weak self] in
                self?.onboardingWindow = nil
            }
        }
    }
}
