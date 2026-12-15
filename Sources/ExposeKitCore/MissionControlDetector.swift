import AppKit
import CoreGraphics
import Foundation

public enum MissionControlDetector {
    static let groupingPreferenceDomain = "com.apple.dock"
    static let groupingPreferenceKey = "expose-group-apps"

    private static let resolvedDockLocalizedName: String = {
        NSRunningApplication
            .runningApplications(withBundleIdentifier: "com.apple.dock")
            .first?
            .localizedName ?? "Dock"
    }()

    private static func isVisible(_ window: RawWindow) -> Bool {
        window.alpha > 0.01 && window.bounds.width >= 1 && window.bounds.height >= 1
    }

    /// Detect Mission Control without relying on `kCGWindowName`. Window names
    /// are hidden from processes without Screen Recording permission, but owner
    /// names, layers and bounds remain available. macOS 27 draws the overview
    /// through WindowManager: layer 19 is the full-screen shield, layer 14 the
    /// Spaces Bar, layer 17 the app-icon layer. Older releases use a Dock
    /// window at layer 18.
    public static func isMissionControlOpen(_ windows: [RawWindow]) -> Bool {
        if windows.contains(where: { window in
            isVisible(window) &&
            window.ownerName == "WindowManager" &&
            (window.layer == 19 || window.layer == 14 || window.layer == 17)
        }) {
            return true
        }

        let dockName = dockLocalizedName
        if windows.contains(where: { isVisible($0) && $0.ownerName == dockName && $0.layer == 18 }) {
            return true
        }

        // Name-based fallbacks for systems/builds where window names are
        // visible (e.g. the app has Screen Recording, or a future macOS).
        if windows.contains(where: { window in
            isVisible(window) &&
            window.ownerName == "WindowManager" &&
            (window.name == "ExposeShieldWindow" ||
             window.name == "Spaces Bar" ||
             window.name == "Window Highlight Overlay" ||
             window.name == "App Icon Window")
        }) {
            return true
        }

        return windows.contains { window in
            isVisible(window) && window.ownerName == dockName && window.name == "appicon"
        }
    }

    public static var dockLocalizedName: String {
        resolvedDockLocalizedName
    }

    /// True when the system is already drawing its own app-icon layer. In that
    /// case ExposeKit should not add a duplicate badge row. Detect by owner and
    /// layer so the check also works without Screen Recording.
    public static func hasSystemAppIcons(_ windows: [RawWindow]) -> Bool {
        if windows.contains(where: {
            isVisible($0) && $0.ownerName == "WindowManager" && $0.layer == 17
        }) {
            return true
        }
        let dockName = dockLocalizedName
        return windows.contains { isVisible($0) && $0.ownerName == dockName && $0.name == "appicon" }
    }

    /// `expose-group-apps` from `com.apple.dock`. Missing value means the macOS
    /// default, which is grouped.
    public static func groupingEnabled() -> Bool {
        let domain = groupingPreferenceDomain as CFString
        _ = CFPreferencesAppSynchronize(domain)
        let value = CFPreferencesCopyAppValue(groupingPreferenceKey as CFString, domain)
        return groupingValueEnabled(value)
    }

    static func groupingValueEnabled(_ value: Any?) -> Bool {
        guard let value else {
            return true
        }
        if let number = value as? NSNumber {
            return number.boolValue
        }
        return true
    }
}
