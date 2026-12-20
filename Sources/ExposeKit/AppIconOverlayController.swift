import AppKit
import ExposeKitCore

@MainActor
final class AppIconOverlayController {
    private var panels: [CGWindowID: NSPanel] = [:]
    private var imageViews: [CGWindowID: NSImageView] = [:]
    private var appliedFrames: [CGWindowID: CGRect] = [:]

    func update(
        windows: [WindowSnapshot],
        systemHasIcons: Bool,
        groupingEnabled: Bool,
        enabled: Bool
    ) {
        let shouldShow = enabled && !groupingEnabled && !systemHasIcons
        guard shouldShow else {
            hide()
            return
        }

        var liveIDs = Set<CGWindowID>()
        for window in windows {
            liveIDs.insert(window.id)
            let panel = panel(for: window)
            let size: CGFloat = 36
            let quartzRect = CGRect(
                x: window.frame.midX - size / 2,
                y: window.frame.maxY + 6,
                width: size,
                height: size
            )
            let cocoaRect = ScreenGeometry.cocoaRect(
                fromQuartz: quartzRect,
                mainScreenHeight: ScreenGeometry.mainScreenHeight
            )
            if appliedFrames[window.id] != cocoaRect {
                panel.setFrame(cocoaRect, display: true)
                appliedFrames[window.id] = cocoaRect
            }
            if !panel.isVisible {
                panel.orderFrontRegardless()
            }
        }

        for (id, panel) in panels where !liveIDs.contains(id) {
            panel.orderOut(nil)
            panel.contentView = nil
            panel.close()
            panels.removeValue(forKey: id)
            imageViews.removeValue(forKey: id)
            appliedFrames.removeValue(forKey: id)
        }
    }

    func hide() {
        for panel in panels.values {
            panel.orderOut(nil)
            panel.contentView = nil
            panel.close()
        }
        panels.removeAll()
        imageViews.removeAll()
        appliedFrames.removeAll()
    }

    private func panel(for window: WindowSnapshot) -> NSPanel {
        if let panel = panels[window.id] {
            return panel
        }

        let size: CGFloat = 36
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: size, height: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: 998)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.canHide = false
        panel.animationBehavior = .none

        let imageView = NSImageView(frame: NSRect(x: 0, y: 0, width: size, height: size))
        imageView.imageScaling = .scaleProportionallyUpOrDown
        let app = NSRunningApplication(processIdentifier: window.pid)
        imageView.image = app?.icon
        panel.contentView = imageView

        panels[window.id] = panel
        imageViews[window.id] = imageView
        return panel
    }
}
