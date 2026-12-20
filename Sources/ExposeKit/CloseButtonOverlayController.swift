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
    private struct PanelHandle {
        let panel: NSPanel
        let buttonView: CloseButtonView
    }

    private var handle: PanelHandle?
    private(set) var target: WindowSnapshot?
    private(set) var shownAt: Date?
    private var closeButtonQuartzRect: CGRect = .zero

    var isVisible: Bool {
        handle?.panel.isVisible ?? false
    }

    var windowID: CGWindowID? {
        guard let number = handle?.panel.windowNumber,
              number > 0,
              let id = UInt32(exactly: number) else {
            return nil
        }
        return id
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

        let handle = ensurePanel()
        handle.panel.setFrame(cocoaRect, display: true)
        DebugLog.write("overlay show target=\(target.id) window=\(handle.panel.windowNumber) quartz=\(quartzRect) level=\(handle.panel.level.rawValue)")
        handle.buttonView.isHighlighted = false
        handle.panel.alphaValue = 1
        handle.panel.orderFrontRegardless()
        shownAt = Date()
    }

    /// Fast hide for transient state changes (gaps, animations). Keeps the
    /// session's panel alive so rapid hovering does not churn window creation.
    func hide() {
        target = nil
        shownAt = nil
        closeButtonQuartzRect = .zero
        handle?.panel.orderOut(nil)
    }

    /// Disposes the underlying window so the next Mission Control session (or
    /// recovery pass) gets a fresh WindowServer window ID and Space membership.
    func teardown() {
        target = nil
        shownAt = nil
        closeButtonQuartzRect = .zero
        guard let handle else {
            return
        }
        self.handle = nil
        DebugLog.write("overlay teardown window=\(handle.panel.windowNumber)")
        handle.panel.orderOut(nil)
        handle.panel.contentView = nil
        handle.panel.close()
    }

    func diagnosticSummary() -> String {
        guard let panel = handle?.panel else {
            return "panel=nil appHidden=\(NSApp.isHidden)"
        }
        let occlusionVisible = panel.occlusionState.contains(.visible)
        return "windowNumber=\(panel.windowNumber) isVisible=\(panel.isVisible) onActiveSpace=\(panel.isOnActiveSpace) occlusionVisible=\(occlusionVisible) level=\(panel.level.rawValue) frame=\(panel.frame) appHidden=\(NSApp.isHidden)"
    }

    func contains(quartzPoint: CGPoint) -> Bool {
        target != nil && closeButtonQuartzRect.contains(quartzPoint)
    }

    func updateHover(quartzPoint: CGPoint) {
        handle?.buttonView.isHighlighted = contains(quartzPoint: quartzPoint)
    }

    private func ensurePanel() -> PanelHandle {
        if let handle {
            return handle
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
        panel.canHide = false
        panel.animationBehavior = .none
        // Mission Control's shield sits above normal windows; keep the close
        // button at level 1000 so it composites above the overview.
        panel.level = NSWindow.Level(rawValue: 1000)

        let buttonView = CloseButtonView(frame: NSRect(x: 0, y: 0, width: 28, height: 28))
        panel.contentView = buttonView
        let handle = PanelHandle(panel: panel, buttonView: buttonView)
        self.handle = handle
        return handle
    }
}
