import Darwin
import Foundation

/// Lightweight development log. Enabled only when EXPOSEKIT_DEBUG=1 (or the
/// `debugLogging` preference is true) so a normal build stays silent and writes
/// no files. The log lives in the user's Library/Logs directory, is created
/// with owner-only permissions, never follows symlinks, and rotates at 2 MB.
enum DebugLog {
    private static let isEnabled: Bool = {
        if ProcessInfo.processInfo.environment["EXPOSEKIT_DEBUG"] == "1" {
            return true
        }
        // Allow a normal LaunchServices launch to opt in through the app's
        // preferences suite (environment variables are not inherited then).
        return UserDefaults(suiteName: SettingsKey.suiteName)?
            .bool(forKey: SettingsKey.debugLogging) == true
    }()

    private static let maxLogSize: off_t = 2 * 1024 * 1024

    static var enabled: Bool {
        isEnabled
    }

    static var logURL: URL {
        let library = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library")
        return library
            .appendingPathComponent("Logs", isDirectory: true)
            .appendingPathComponent("ExposeKit", isDirectory: true)
            .appendingPathComponent("exposekit-debug.log")
    }

    static func write(_ message: String) {
        guard enabled else {
            return
        }

        let line = "[\(Date())] \(message)\n"
        guard let data = line.data(using: .utf8) else {
            return
        }

        let url = logURL
        let directory = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        rotateIfNeeded(at: url)

        let descriptor = open(
            url.path,
            O_WRONLY | O_APPEND | O_CREAT | O_NOFOLLOW,
            mode_t(S_IRUSR | S_IWUSR)
        )
        if descriptor >= 0 {
            data.withUnsafeBytes { buffer in
                guard let base = buffer.baseAddress else {
                    return
                }
                var offset = 0
                while offset < buffer.count {
                    let written = Darwin.write(
                        descriptor,
                        base.advanced(by: offset),
                        buffer.count - offset
                    )
                    if written > 0 {
                        offset += written
                    } else if written < 0, errno == EINTR {
                        continue
                    } else {
                        break
                    }
                }
            }
            _ = close(descriptor)
        }
        NSLog("ExposeKit: \(message)")
    }

    private static func rotateIfNeeded(at url: URL) {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attributes[.size] as? NSNumber,
              size.int64Value >= maxLogSize else {
            return
        }
        let rotatedURL = url.appendingPathExtension("1")
        try? FileManager.default.removeItem(at: rotatedURL)
        try? FileManager.default.moveItem(at: url, to: rotatedURL)
    }
}
