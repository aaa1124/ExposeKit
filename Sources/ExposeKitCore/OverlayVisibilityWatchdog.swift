import CoreGraphics
import Foundation

/// Detects when an ordered-in overlay panel disappears from the window server's
/// on-screen window list so the monitor can tear down and recreate it.
public struct OverlayVisibilityWatchdog {
    public private(set) var missingPolls = 0
    public private(set) var recoveriesInSession = 0

    private var lastExpectedWindowID: CGWindowID?
    private let requiredMissingPolls: Int
    private let minimumVisibleDuration: TimeInterval
    private let maxRecoveriesPerSession: Int

    public init(
        requiredMissingPolls: Int = 2,
        minimumVisibleDuration: TimeInterval = 0.10,
        maxRecoveriesPerSession: Int = 1
    ) {
        self.requiredMissingPolls = requiredMissingPolls
        self.minimumVisibleDuration = minimumVisibleDuration
        self.maxRecoveriesPerSession = maxRecoveriesPerSession
    }

    public mutating func resetSession() {
        missingPolls = 0
        recoveriesInSession = 0
        lastExpectedWindowID = nil
    }

    public mutating func resetVisibility() {
        missingPolls = 0
        lastExpectedWindowID = nil
    }

    /// Evaluates whether the expected overlay window is missing from the latest
    /// on-screen window list and warrants a teardown/recreate recovery.
    public mutating func shouldRecover(
        expectedWindowID: CGWindowID?,
        shownAt: Date?,
        in rawWindows: [RawWindow],
        at now: Date
    ) -> Bool {
        guard let expectedWindowID, let shownAt else {
            resetVisibility()
            return false
        }

        if expectedWindowID != lastExpectedWindowID {
            missingPolls = 0
            lastExpectedWindowID = expectedWindowID
        }

        let isOnScreen = rawWindows.contains { window in
            window.id == expectedWindowID &&
            window.alpha > 0.01 &&
            window.bounds.width >= 1 &&
            window.bounds.height >= 1
        }

        if isOnScreen {
            missingPolls = 0
            return false
        }

        guard recoveriesInSession < maxRecoveriesPerSession else {
            return false
        }

        guard now.timeIntervalSince(shownAt) >= minimumVisibleDuration else {
            return false
        }

        missingPolls += 1
        guard missingPolls >= requiredMissingPolls else {
            return false
        }

        recoveriesInSession += 1
        resetVisibility()
        return true
    }
}
