import CoreGraphics
import Foundation

public enum ScreenGeometry {
    /// Height of the main display in points. Quartz global coordinates use a
    /// top-left origin; Cocoa uses a bottom-left origin anchored to this height.
    public static var mainScreenHeight: CGFloat {
        CGFloat(CGDisplayBounds(CGMainDisplayID()).height)
    }

    public static func quartzPoint(fromCocoa point: CGPoint, mainScreenHeight: CGFloat) -> CGPoint {
        CGPoint(x: point.x, y: mainScreenHeight - point.y)
    }

    public static func cocoaPoint(fromQuartz point: CGPoint, mainScreenHeight: CGFloat) -> CGPoint {
        CGPoint(x: point.x, y: mainScreenHeight - point.y)
    }

    /// Convert a Quartz rect (top-left origin) to a Cocoa rect (bottom-left origin).
    public static func cocoaRect(fromQuartz rect: CGRect, mainScreenHeight: CGFloat) -> CGRect {
        CGRect(
            x: rect.minX,
            y: mainScreenHeight - rect.maxY,
            width: rect.width,
            height: rect.height
        )
    }

    /// The 28×28 close-button rect, centred on the thumbnail's top-left corner.
    public static func closeButtonRect(forThumbnail frame: CGRect) -> CGRect {
        CGRect(
            x: frame.minX - 17,
            y: frame.minY - 16,
            width: 28,
            height: 28
        )
    }

    public static func contains(_ point: CGPoint, in rect: CGRect) -> Bool {
        rect.contains(point)
    }
}

public enum SpatialNavigation {
    /// Pick the closest thumbnail in the requested direction. Candidates must be
    /// strictly ahead; off-axis distance is penalised so a window directly in
    /// front wins over a closer but diagonally-off window.
    public static func nearestWindow(
        from point: CGPoint,
        direction: ArrowDirection,
        windows: [WindowSnapshot]
    ) -> WindowSnapshot? {
        var best: (window: WindowSnapshot, score: CGFloat)?

        for window in windows {
            let center = window.center
            let dx = center.x - point.x
            let dy = center.y - point.y
            let primary: CGFloat
            let secondary: CGFloat

            switch direction {
            case .left:
                guard dx < -1 else { continue }
                primary = -dx
                secondary = abs(dy)
            case .right:
                guard dx > 1 else { continue }
                primary = dx
                secondary = abs(dy)
            case .up:
                guard dy < -1 else { continue }
                primary = -dy
                secondary = abs(dx)
            case .down:
                guard dy > 1 else { continue }
                primary = dy
                secondary = abs(dx)
            }

            // Prefer straight ahead. The 1.6 factor keeps a window roughly in
            // the requested direction from losing to a much closer diagonal one.
            let score = primary + secondary * 1.6
            if best == nil || score < best!.score {
                best = (window, score)
            }
        }

        return best?.window
    }
}
