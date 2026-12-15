import ApplicationServices
import CoreGraphics
import Foundation

/// A raw window-server window record, in Quartz global coordinates
/// (origin at the top-left of the main display, y growing down).
public struct RawWindow: Identifiable, Sendable {
    public let id: CGWindowID
    public let ownerName: String
    public let ownerPID: pid_t
    public let name: String
    public let layer: Int
    public let bounds: CGRect
    public let alpha: Double

    public init(
        id: CGWindowID,
        ownerName: String,
        ownerPID: pid_t,
        name: String,
        layer: Int,
        bounds: CGRect,
        alpha: Double
    ) {
        self.id = id
        self.ownerName = ownerName
        self.ownerPID = ownerPID
        self.name = name
        self.layer = layer
        self.bounds = bounds
        self.alpha = alpha
    }
}

/// A Mission Control thumbnail plus the Accessibility element that can act on it.
public struct WindowSnapshot: Identifiable {
    public let id: CGWindowID
    public let axElement: AXUIElement
    public let pid: pid_t
    /// Thumbnail frame in Quartz global coordinates.
    public let frame: CGRect
    public let title: String
    public let appName: String
    public let bundleIdentifier: String?

    public init(
        id: CGWindowID,
        axElement: AXUIElement,
        pid: pid_t,
        frame: CGRect,
        title: String,
        appName: String,
        bundleIdentifier: String?
    ) {
        self.id = id
        self.axElement = axElement
        self.pid = pid
        self.frame = frame
        self.title = title
        self.appName = appName
        self.bundleIdentifier = bundleIdentifier
    }

    public var center: CGPoint {
        CGPoint(x: frame.midX, y: frame.midY)
    }

    public func isSameTarget(as other: WindowSnapshot) -> Bool {
        id == other.id &&
        pid == other.pid &&
        frame == other.frame
    }
}

public enum ArrowDirection: Sendable {
    case left
    case right
    case up
    case down
}
