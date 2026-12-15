import AppKit
import Foundation

extension Notification.Name {
    static let exposeKitShowSettings = Notification.Name("io.github.exposekit.ExposeKit.showSettings")
}

@MainActor
enum SingleInstance {
    /// If another copy is running, ask it to show its Settings window, bring it
    /// forward, and report true so this copy can terminate.
    @discardableResult
    static func enforce() -> Bool {
        guard let bundleIdentifier = Bundle.main.bundleIdentifier else {
            return false
        }
        let others = NSRunningApplication
            .runningApplications(withBundleIdentifier: bundleIdentifier)
            .filter { $0.processIdentifier != getpid() }

        guard let other = others.first else {
            return false
        }

        DistributedNotificationCenter.default().postNotificationName(
            .exposeKitShowSettings,
            object: nil,
            userInfo: nil,
            deliverImmediately: true
        )
        _ = other.activate(options: [.activateIgnoringOtherApps])
        return true
    }
}
