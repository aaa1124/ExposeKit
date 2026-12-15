import Foundation

/// User-facing instructions for the system permission ExposeKit needs to drive
/// other apps' windows through the Accessibility API.
///
/// Apple renamed and restructured this permission several times:
/// - macOS 13–26: Privacy & Security → Accessibility, toggled in the app list.
/// - macOS 27.0–27.2: renamed to Device Control and Data Access.
/// - macOS 27.3+: split into Accessibility (assistive apps only) and
///   System & App Protection Override. macOS no longer prompts; the user must
///   add ExposeKit manually and confirm the override.
public struct PermissionGuidance: Equatable, Sendable {
    public enum Flow: Equatable, Sendable {
        /// macOS 13–26: "Accessibility" pane, toggle ExposeKit on.
        case accessibilityPane
        /// macOS 27.0–27.2: "Device Control and Data Access" pane.
        case deviceControlPane
        /// macOS 27.3+: "System & App Protection Override" manual add flow.
        case systemAndAppProtectionOverride
    }

    public let flow: Flow
    /// Name of the permission as shown in the current macOS's System Settings.
    public let permissionName: String
    /// Breadcrumb to the pane in System Settings.
    public let settingsPath: String
    /// Title of the button that opens the pane.
    public let openButtonTitle: String
    /// True when macOS no longer shows a request prompt and the user must add
    /// ExposeKit with the + button in System Settings.
    public let requiresManualAdd: Bool
    /// Extra context to show before the steps, when the flow is not obvious.
    public let note: String?
    /// Ordered steps to perform in System Settings, after opening the pane.
    public let steps: [String]

    public static func forVersion(_ version: OperatingSystemVersion) -> PermissionGuidance {
        if version.majorVersion > 27 || (version.majorVersion == 27 && version.minorVersion >= 3) {
            return systemAndAppProtectionOverride
        }
        if version.majorVersion == 27 {
            return deviceControl
        }
        return accessibility
    }

    public static var current: PermissionGuidance {
        forVersion(ProcessInfo.processInfo.operatingSystemVersion)
    }

    private static let accessibility = PermissionGuidance(
        flow: .accessibilityPane,
        permissionName: "Accessibility",
        settingsPath: "System Settings → Privacy & Security → Accessibility",
        openButtonTitle: "Open Accessibility Settings",
        requiresManualAdd: false,
        note: nil,
        steps: [
            "Turn on ExposeKit in the app list.",
            "Return to ExposeKit and click Check Again.",
        ]
    )

    private static let deviceControl = PermissionGuidance(
        flow: .deviceControlPane,
        permissionName: "Device Control and Data Access",
        settingsPath: "System Settings → Privacy & Security → Device Control and Data Access",
        openButtonTitle: "Open Device Control Settings",
        requiresManualAdd: false,
        note: nil,
        steps: [
            "Turn on ExposeKit and allow it to control your Mac.",
            "Return to ExposeKit and click Check Again.",
        ]
    )

    private static let systemAndAppProtectionOverride = PermissionGuidance(
        flow: .systemAndAppProtectionOverride,
        permissionName: "System & App Protection Override",
        settingsPath: "System Settings → Privacy & Security → System & App Protection Override",
        openButtonTitle: "Open System Settings",
        requiresManualAdd: true,
        note: "macOS 27.3 no longer shows a permission prompt; add ExposeKit manually. The Accessibility pane is only for assistive apps.",
        steps: [
            "Click + under the app list and choose ExposeKit.app.",
            "In the dialog, click Override System Protections.",
            "Click OK on each capability, then click Allow System & App Protection Override and authenticate.",
            "Return to ExposeKit and click Check Again.",
        ]
    )
}
