import AppKit
import ApplicationServices
import CoreGraphics
import Darwin
import Foundation

public enum WindowDiscovery {
    /// Upper bound for every synchronous Accessibility call so a hung target
    /// app cannot stall ExposeKit (or the event tap) for the 6 s default.
    public static let axMessagingTimeout: Float = 0.25

    private typealias AXGetWindowFn = @convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError

    private static let getWindowFn: AXGetWindowFn? = {
        let rtldDefault = UnsafeMutableRawPointer(bitPattern: -2)
        guard let symbol = dlsym(rtldDefault, "_AXUIElementGetWindow")
                ?? dlsym(rtldDefault, "__AXUIElementGetWindow") else {
            return nil
        }
        return unsafeBitCast(symbol, to: AXGetWindowFn.self)
    }()

    private struct PIDCacheEntry {
        let timestamp: Date
        let windows: [AXUIElement]
        let byWindowID: [CGWindowID: AXUIElement]
        let titles: [CGWindowID: String]
    }

    @MainActor private static var axCache: [pid_t: PIDCacheEntry] = [:]
    private static let axCacheLifetime: TimeInterval = 0.4

    @MainActor
    public static func invalidateCache() {
        axCache = [:]
    }

    private static let excludedOwners: Set<String> = [
        "Window Server",
        "WindowManager",
        "Dock",
        "MenuBarAgent",
        "Notification Center",
        "Control Center",
        "Spotlight",
        "SystemUIServer",
        "loginwindow",
        "Wallpaper",
        "Mission Control",
    ]

    private static let excludedBundleIDs: Set<String> = [
        "com.apple.dock",
        "com.apple.windowmanager",
        "com.apple.windowserver",
        "com.apple.menubaragent",
        "com.apple.notificationcenterui",
        "com.apple.controlcenter",
        "com.apple.spotlight",
        "com.apple.systemuiserver",
        "com.apple.loginwindow",
        "com.apple.wallpaper.agent",
        "com.apple.exposelauncher",
    ]

    private static let minimumWindowDimension: CGFloat = 24

    /// Read the on-screen window list. Bounds are Quartz global coordinates.
    public static func rawWindows() -> [RawWindow] {
        let options = CGWindowListOption(arrayLiteral: .optionOnScreenOnly, .excludeDesktopElements)
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return []
        }

        return list.compactMap { info -> RawWindow? in
            guard
                let number = info[kCGWindowNumber as String] as? NSNumber,
                let pid = info[kCGWindowOwnerPID as String] as? NSNumber,
                let owner = info[kCGWindowOwnerName as String] as? String
            else {
                return nil
            }

            let name = info[kCGWindowName as String] as? String ?? ""
            let layer = (info[kCGWindowLayer as String] as? NSNumber)?.intValue ?? 0
            let alpha = (info[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1
            let bounds: CGRect
            if let dictionary = info[kCGWindowBounds as String] as? [String: Any],
               let x = (dictionary["X"] as? NSNumber)?.doubleValue,
               let y = (dictionary["Y"] as? NSNumber)?.doubleValue,
               let width = (dictionary["Width"] as? NSNumber)?.doubleValue,
               let height = (dictionary["Height"] as? NSNumber)?.doubleValue {
                bounds = CGRect(x: x, y: y, width: width, height: height)
            } else {
                bounds = .zero
            }

            return RawWindow(
                id: CGWindowID(number.uint32Value),
                ownerName: owner,
                ownerPID: pid_t(pid.int32Value),
                name: name,
                layer: layer,
                bounds: bounds,
                alpha: alpha
            )
        }
    }

    /// Pure candidate filter used by `capture`. Localized system processes are
    /// excluded primarily by bundle identifier rather than by English owner names.
    static func isCandidateWindow(_ window: RawWindow, bundleIdentifier: String?) -> Bool {
        guard window.layer == 0,
              window.ownerPID != getpid(),
              window.alpha > 0.01,
              window.bounds.width >= minimumWindowDimension,
              window.bounds.height >= minimumWindowDimension else {
            return false
        }
        if excludedOwners.contains(window.ownerName) {
            return false
        }
        if let bundleIdentifier,
           excludedBundleIDs.contains(bundleIdentifier.lowercased()) {
            return false
        }
        return true
    }

    /// Convert the raw on-screen windows into Mission Control thumbnails with
    /// their matching AX elements. Returns an empty array when Mission Control
    /// is not open.
    @MainActor
    public static func capture(rawWindows: [RawWindow]? = nil) -> [WindowSnapshot] {
        let raw = rawWindows ?? self.rawWindows()
        guard MissionControlDetector.isMissionControlOpen(raw) else {
            return []
        }

        let now = Date()
        let ownerPIDs = Set(raw.filter { $0.layer == 0 && $0.ownerPID != getpid() }.map(\.ownerPID))
        axCache = axCache.filter { ownerPIDs.contains($0.key) }

        var runningByPID: [pid_t: NSRunningApplication] = [:]
        for pid in ownerPIDs {
            if let app = NSRunningApplication(processIdentifier: pid) {
                runningByPID[pid] = app
            }
        }

        let candidates = raw.filter { window in
            let bundleIdentifier = runningByPID[window.ownerPID]?.bundleIdentifier
            return isCandidateWindow(window, bundleIdentifier: bundleIdentifier)
        }

        guard !candidates.isEmpty else {
            return []
        }

        let candidateIDs = Set(candidates.map(\.id))
        let candidatePIDs = Set(candidates.map(\.ownerPID))

        var axByWindowID: [CGWindowID: AXUIElement] = [:]
        var titleByWindowID: [CGWindowID: String] = [:]
        var axWindowsByPID: [pid_t: [AXUIElement]] = [:]

        for pid in candidatePIDs {
            let entry: PIDCacheEntry
            if let cached = axCache[pid],
               now.timeIntervalSince(cached.timestamp) < axCacheLifetime {
                entry = cached
            } else {
                entry = fetchPIDEntry(pid: pid, now: now)
                axCache[pid] = entry
            }

            axWindowsByPID[pid] = entry.windows
            for (windowID, element) in entry.byWindowID where candidateIDs.contains(windowID) {
                axByWindowID[windowID] = element
                if let title = entry.titles[windowID] {
                    titleByWindowID[windowID] = title
                }
            }
        }

        // Public-API fallback for the rare case where the private window-ID
        // symbol is unavailable. Duplicate titles are left unmatched rather than
        // risking the wrong window.
        if getWindowFn == nil || axByWindowID.isEmpty {
            for (pid, windows) in axWindowsByPID {
                var unmatched = candidates.filter { $0.ownerPID == pid && axByWindowID[$0.id] == nil }
                guard !unmatched.isEmpty else { continue }

                if unmatched.count == 1, windows.count == 1, let raw = unmatched.first {
                    axByWindowID[raw.id] = windows[0]
                    let title = stringAttribute(windows[0], kAXTitleAttribute)
                    if !title.isEmpty {
                        titleByWindowID[raw.id] = title
                    }
                    continue
                }

                for window in windows {
                    guard !unmatched.isEmpty else { break }
                    let title = stringAttribute(window, kAXTitleAttribute)
                    let matches = unmatched.filter { raw in
                        titlesMatch(title, raw.name)
                    }
                    if matches.count == 1, let raw = matches.first {
                        axByWindowID[raw.id] = window
                        if !title.isEmpty {
                            titleByWindowID[raw.id] = title
                        }
                        unmatched.removeAll { $0.id == raw.id }
                    }
                }
            }
        }

        return candidates.compactMap { raw -> WindowSnapshot? in
            guard let axElement = axByWindowID[raw.id] else {
                return nil
            }
            let running = runningByPID[raw.ownerPID]
            let axTitle = titleByWindowID[raw.id] ?? ""
            let title = axTitle.isEmpty ? raw.name : axTitle
            return WindowSnapshot(
                id: raw.id,
                axElement: axElement,
                pid: raw.ownerPID,
                frame: raw.bounds,
                title: title,
                appName: running?.localizedName ?? raw.ownerName,
                bundleIdentifier: running?.bundleIdentifier
            )
        }
    }

    private static func fetchPIDEntry(pid: pid_t, now: Date) -> PIDCacheEntry {
        let application = AXUIElementCreateApplication(pid)
        _ = AXUIElementSetMessagingTimeout(application, axMessagingTimeout)

        guard let value = copyAttribute(application, kAXWindowsAttribute),
              let windows = value as? [AXUIElement] else {
            return PIDCacheEntry(timestamp: now, windows: [], byWindowID: [:], titles: [:])
        }

        var byWindowID: [CGWindowID: AXUIElement] = [:]
        var titles: [CGWindowID: String] = [:]
        for window in windows {
            _ = AXUIElementSetMessagingTimeout(window, axMessagingTimeout)
            guard let windowID = windowID(of: window) else {
                continue
            }
            byWindowID[windowID] = window
            let title = stringAttribute(window, kAXTitleAttribute)
            if !title.isEmpty {
                titles[windowID] = title
            }
        }
        return PIDCacheEntry(timestamp: now, windows: windows, byWindowID: byWindowID, titles: titles)
    }

    public static func windowID(of element: AXUIElement) -> CGWindowID? {
        guard let getWindowFn else {
            return nil
        }
        _ = AXUIElementSetMessagingTimeout(element, axMessagingTimeout)
        var windowID: CGWindowID = 0
        let result = getWindowFn(element, &windowID)
        guard result == .success, windowID != 0 else {
            return nil
        }
        return windowID
    }

    public static func copyAttribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        _ = AXUIElementSetMessagingTimeout(element, axMessagingTimeout)
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(element, name as CFString, &value)
        guard result == .success else {
            return nil
        }
        return value
    }

    public static func stringAttribute(_ element: AXUIElement, _ name: String) -> String {
        (copyAttribute(element, name) as? String) ?? ""
    }

    private static func titlesMatch(_ axTitle: String, _ windowName: String) -> Bool {
        let a = axTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let b = windowName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !a.isEmpty, !b.isEmpty else {
            return false
        }
        if a == b {
            return true
        }
        // CGWindow names are often a prefix of the full AX title (or vice versa).
        return a.hasPrefix(b) || b.hasPrefix(a)
    }
}
