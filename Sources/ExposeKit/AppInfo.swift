import Foundation

enum AppInfo {
    static let name = "ExposeKit"
    static let bundleIdentifier = "io.github.exposekit.ExposeKit"
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0"
    static let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"

    /// Replace this before publishing so "Check for Updates…" and "Source"
    /// point at your repository.
    static let repositoryURL = URL(string: "https://github.com/your-github-username/ExposeKit")!
    static let releasesURL = repositoryURL.appendingPathComponent("releases")
    static let issuesURL = repositoryURL.appendingPathComponent("issues")
}
