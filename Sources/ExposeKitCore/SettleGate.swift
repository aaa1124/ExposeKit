import CoreGraphics
import Foundation

/// Tracks when Mission Control's thumbnail layout is stable enough to show
/// overlays. Kept in the core module so the timing/state rules are unit-testable
/// without AppKit or a live Mission Control session.
public struct SettleGate {
    public private(set) var isSettled = false
    public private(set) var stableTicks = 0

    private var lastFrames: [CGWindowID: CGRect] = [:]
    private var openedAt = Date.distantPast
    private var suppressUntil = Date.distantPast
    private let requiredStableTicks: Int
    private let minimumOpenDuration: TimeInterval
    private let suppressDuration: TimeInterval

    public init(
        requiredStableTicks: Int = 2,
        minimumOpenDuration: TimeInterval = 0.15,
        suppressDuration: TimeInterval = 0.25
    ) {
        self.requiredStableTicks = requiredStableTicks
        self.minimumOpenDuration = minimumOpenDuration
        self.suppressDuration = suppressDuration
    }

    public mutating func reset() {
        isSettled = false
        stableTicks = 0
        lastFrames = [:]
        openedAt = .distantPast
        suppressUntil = .distantPast
    }

    public mutating func open(at now: Date) {
        isSettled = false
        stableTicks = 0
        lastFrames = [:]
        openedAt = now
        suppressUntil = .distantPast
    }

    public mutating func dismiss(at now: Date) {
        isSettled = false
        stableTicks = 0
        lastFrames = [:]
        suppressUntil = now.addingTimeInterval(suppressDuration)
    }

    /// Updates the gate with the latest thumbnail frames. Returns true when a
    /// previously settled layout moved again, in which case the gate dismisses
    /// itself and the caller should hide its overlays immediately.
    @discardableResult
    public mutating func update(frames: [CGWindowID: CGRect], at now: Date) -> Bool {
        var movedAfterSettle = false

        if !frames.isEmpty && frames == lastFrames {
            stableTicks += 1
        } else {
            if isSettled {
                movedAfterSettle = true
                dismiss(at: now)
            }
            stableTicks = 0
            lastFrames = frames
        }

        if stableTicks >= requiredStableTicks,
           now.timeIntervalSince(openedAt) >= minimumOpenDuration,
           now >= suppressUntil {
            isSettled = true
        }

        return movedAfterSettle
    }
}
