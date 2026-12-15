import AppKit
import ExposeKitCore
import Foundation

final class CloseButtonView: NSView {
    var isHighlighted = false {
        didSet {
            if isHighlighted != oldValue {
                needsDisplay = true
            }
        }
    }

    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        NSGraphicsContext.current?.saveGraphicsState()

        let circle = bounds.insetBy(dx: 2.8, dy: 2.8)
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.38)
        shadow.shadowBlurRadius = 2.2
        shadow.shadowOffset = NSSize(width: 0, height: -0.6)
        shadow.set()

        (isHighlighted ? NSColor(white: 0.94, alpha: 1) : NSColor(white: 0.99, alpha: 0.97)).setFill()
        NSBezierPath(ovalIn: circle).fill()
        NSGraphicsContext.current?.restoreGraphicsState()

        NSColor.black.withAlphaComponent(0.10).setStroke()
        let border = NSBezierPath(ovalIn: circle)
        border.lineWidth = 0.6
        border.stroke()

        let xColor = NSColor(white: 0.42, alpha: 1)
        xColor.setStroke()
        let cross = NSBezierPath()
        let center = NSPoint(x: bounds.midX, y: bounds.midY)
        let arm: CGFloat = 5.2
        cross.lineWidth = 2.3
        cross.lineCapStyle = .round
        cross.move(to: NSPoint(x: center.x - arm, y: center.y - arm))
        cross.line(to: NSPoint(x: center.x + arm, y: center.y + arm))
        cross.move(to: NSPoint(x: center.x - arm, y: center.y + arm))
        cross.line(to: NSPoint(x: center.x + arm, y: center.y - arm))
        cross.stroke()
    }
}

@MainActor
final class CloseButtonOverlayController {
    private var panel: NSPanel?
    private let buttonView = CloseButtonView(frame: NSRect(x: 0, y: 0, width: 28, height: 28))
    private(set) var target: WindowSnapshot?
    private var closeButtonQuartzRect: CGRect = .zero

    var isVisible: Bool {
        panel?.isVisible ?? false
    }

    func show(for target: WindowSnapshot) {
        // Pin the panel to the position it was shown at. Repositioning on a
        // frame change would drag the button along with Mission Control's
        // closing animation; the monitor hides the overlay instead.
        if let current = self.target,
           current.id == target.id,
           current.pid == target.pid,
           isVisible {
            return
        }

        self.target = target
        let quartzRect = ScreenGeometry.closeButtonRect(forThumbnail: target.frame)
        closeButtonQuartzRect = quartzRect

        let cocoaRect = ScreenGeometry.cocoaRect(
            fromQuartz: quartzRect,
            mainScreenHeight: ScreenGeometry.mainScreenHeight
        )

        let panel = ensurePanel()
        panel.setFrame(cocoaRect, display: true)
        DebugLog.write("overlay show target=\(target.id) quartz=\(quartzRect) level=\(panel.level.rawValue)")
        buttonView.isHighlighted = false
        panel.alphaValue = 1
        panel.orderFrontRegardless()
    }

    func hide() {
        target = nil
        closeButtonQuartzRect = .zero
        panel?.orderOut(nil)
    }

    func contains(quartzPoint: CGPoint) -> Bool {
        target != nil && closeButtonQuartzRect.contains(quartzPoint)
    }

    func updateHover(quartzPoint: CGPoint) {
        buttonView.isHighlighted = contains(quartzPoint: quartzPoint)
    }

    private func ensurePanel() -> NSPanel {
        if let panel {
            return panel
        }

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 28, height: 28),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.isFloatingPanel = true
        panel.becomesKeyOnlyIfNeeded = true
        panel.animationBehavior = .none
        // `isFloatingPanel` resets the level to .floating, so set the custom
        // level after it. Mission Control's shield is above normal windows.
        panel.level = NSWindow.Level(rawValue: 1000)
        panel.contentView = buttonView
        self.panel = panel
        return panel
    }
}
