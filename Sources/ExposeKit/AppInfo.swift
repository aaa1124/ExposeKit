import Foundation

enum AppInfo {
    static let name = "ExposeKit"
    static let bundleIdentifier = "io.github.exposekit.ExposeKit"
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.2.0"
    static let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "2"

    /// Repository links used by the Settings window and diagnostics.
    /// The update feed URL lives in Resources/Info.plist (`SUFeedURL`).
    static let repositoryURL = URL(string: "https://github.com/aaa1124/ExposeKit")!
    static let issuesURL = repositoryURL.appendingPathComponent("issues")
}
