import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

public enum Permissions {
    public static var isAccessibilityTrusted: Bool {
        AXIsProcessTrusted()
    }

    /// Ask the system to show its Accessibility prompt. The prompt only appears
    /// once per app identity; the Settings pane is the reliable fallback.
    /// On macOS 27.3 and later macOS no longer prompts for this access; the user
    /// must add the app manually in System & App Protection Override. Check
    /// `PermissionGuidance.current.requiresManualAdd` before prompting.
    @discardableResult
    public static func requestAccessibility() -> Bool {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    public static func openAccessibilitySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else {
            return
        }
        NSWorkspace.shared.open(url)
    }

    /// Keyboard event taps also need Input Monitoring on recent macOS releases.
    public static var isInputMonitoringGranted: Bool {
        CGPreflightListenEventAccess()
    }

    @discardableResult
    public static func requestInputMonitoring() -> Bool {
        CGRequestListenEventAccess()
    }

    public static func openInputMonitoringSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") else {
            return
        }
        NSWorkspace.shared.open(url)
    }
}
