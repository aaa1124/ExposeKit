import Foundation

public enum SettingsKey {
    public static let closeButtonEnabled = "showCloseButton"
    public static let middleClickEnabled = "middleClickClosesWindow"
    public static let closeWindowHotKeyEnabled = "closeWindowHotKey"
    public static let closeAllWindowsHotKeyEnabled = "closeAllWindowsHotKey"
    public static let hideAppHotKeyEnabled = "hideAppHotKey"
    public static let hideOtherAppsHotKeyEnabled = "hideOtherAppsHotKey"
    public static let quitAppHotKeyEnabled = "quitAppHotKey"
    public static let minimizeWindowHotKeyEnabled = "minimizeWindowHotKey"
    public static let arrowNavigationEnabled = "arrowNavigation"
    public static let showAppIcons = "showAppIcons"
    public static let hasCompletedOnboarding = "completedOnboarding"
    public static let debugLogging = "debugLogging"
    public static let suiteName = "io.github.exposekit.preferences"
}

@MainActor
final class SettingsStore: ObservableObject {
    private let defaults: UserDefaults

    @Published var closeButtonEnabled: Bool {
        didSet { defaults.set(closeButtonEnabled, forKey: SettingsKey.closeButtonEnabled) }
    }
    @Published var middleClickEnabled: Bool {
        didSet { defaults.set(middleClickEnabled, forKey: SettingsKey.middleClickEnabled) }
    }
    @Published var closeWindowHotKeyEnabled: Bool {
        didSet { defaults.set(closeWindowHotKeyEnabled, forKey: SettingsKey.closeWindowHotKeyEnabled) }
    }
    @Published var closeAllWindowsHotKeyEnabled: Bool {
        didSet { defaults.set(closeAllWindowsHotKeyEnabled, forKey: SettingsKey.closeAllWindowsHotKeyEnabled) }
    }
    @Published var hideAppHotKeyEnabled: Bool {
        didSet { defaults.set(hideAppHotKeyEnabled, forKey: SettingsKey.hideAppHotKeyEnabled) }
    }
    @Published var hideOtherAppsHotKeyEnabled: Bool {
        didSet { defaults.set(hideOtherAppsHotKeyEnabled, forKey: SettingsKey.hideOtherAppsHotKeyEnabled) }
    }
    @Published var quitAppHotKeyEnabled: Bool {
        didSet { defaults.set(quitAppHotKeyEnabled, forKey: SettingsKey.quitAppHotKeyEnabled) }
    }
    @Published var minimizeWindowHotKeyEnabled: Bool {
        didSet { defaults.set(minimizeWindowHotKeyEnabled, forKey: SettingsKey.minimizeWindowHotKeyEnabled) }
    }
    @Published var arrowNavigationEnabled: Bool {
        didSet { defaults.set(arrowNavigationEnabled, forKey: SettingsKey.arrowNavigationEnabled) }
    }
    @Published var showAppIcons: Bool {
        didSet { defaults.set(showAppIcons, forKey: SettingsKey.showAppIcons) }
    }
    @Published var hasCompletedOnboarding: Bool {
        didSet { defaults.set(hasCompletedOnboarding, forKey: SettingsKey.hasCompletedOnboarding) }
    }

    init(defaults: UserDefaults = UserDefaults(suiteName: SettingsKey.suiteName) ?? .standard) {
        self.defaults = defaults
        self.closeButtonEnabled = Self.bool(defaults, SettingsKey.closeButtonEnabled, true)
        self.middleClickEnabled = Self.bool(defaults, SettingsKey.middleClickEnabled, true)
        self.closeWindowHotKeyEnabled = Self.bool(defaults, SettingsKey.closeWindowHotKeyEnabled, true)
        self.closeAllWindowsHotKeyEnabled = Self.bool(defaults, SettingsKey.closeAllWindowsHotKeyEnabled, true)
        self.hideAppHotKeyEnabled = Self.bool(defaults, SettingsKey.hideAppHotKeyEnabled, true)
        self.hideOtherAppsHotKeyEnabled = Self.bool(defaults, SettingsKey.hideOtherAppsHotKeyEnabled, true)
        self.quitAppHotKeyEnabled = Self.bool(defaults, SettingsKey.quitAppHotKeyEnabled, true)
        self.minimizeWindowHotKeyEnabled = Self.bool(defaults, SettingsKey.minimizeWindowHotKeyEnabled, true)
        self.arrowNavigationEnabled = Self.bool(defaults, SettingsKey.arrowNavigationEnabled, true)
        self.showAppIcons = Self.bool(defaults, SettingsKey.showAppIcons, true)
        self.hasCompletedOnboarding = Self.bool(defaults, SettingsKey.hasCompletedOnboarding, false)
    }

    private static func bool(_ defaults: UserDefaults, _ key: String, _ fallback: Bool) -> Bool {
        guard defaults.object(forKey: key) != nil else {
            return fallback
        }
        return defaults.bool(forKey: key)
    }
}
