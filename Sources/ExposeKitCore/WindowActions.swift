import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

public enum WindowActions {
    // MARK: - Queries

    public static func window(under point: CGPoint, in windows: [WindowSnapshot]) -> WindowSnapshot? {
        windows.first { $0.frame.contains(point) }
    }

    public static func window(underMouseIn windows: [WindowSnapshot]) -> WindowSnapshot? {
        let cocoa = NSEvent.mouseLocation
        let quartz = ScreenGeometry.quartzPoint(
            fromCocoa: cocoa,
            mainScreenHeight: ScreenGeometry.mainScreenHeight
        )
        return window(under: quartz, in: windows)
    }

    // MARK: - Actions

    @discardableResult
    public static func close(_ window: WindowSnapshot) -> Bool {
        if let button = elementAttribute(window.axElement, kAXCloseButtonAttribute),
           perform(kAXPressAction as CFString, on: button) {
            return true
        }

        // Some windows (sheets, panels, tabbed windows) only expose a cancel
        // button. This mirrors the fallback used by Mission Control Plus.
        if let button = elementAttribute(window.axElement, kAXCancelButtonAttribute),
           perform(kAXPressAction as CFString, on: button) {
            return true
        }

        return false
    }

    @MainActor
    public static func closeAll(_ window: WindowSnapshot, from windows: [WindowSnapshot]) async {
        let siblings = windows.filter { $0.pid == window.pid }
        for sibling in siblings {
            _ = close(sibling)
            try? await Task.sleep(nanoseconds: 30_000_000)
        }
    }

    @discardableResult
    public static func minimize(_ window: WindowSnapshot) -> Bool {
        guard let button = elementAttribute(window.axElement, kAXMinimizeButtonAttribute) else {
            return false
        }
        return perform(kAXPressAction as CFString, on: button)
    }

    @discardableResult
    public static func hideApp(_ window: WindowSnapshot) -> Bool {
        guard let app = NSRunningApplication(processIdentifier: window.pid) else {
            return false
        }
        return app.hide()
    }

    public static func hideOthers(_ window: WindowSnapshot) {
        for app in NSWorkspace.shared.runningApplications {
            guard app.activationPolicy == .regular,
                  app.processIdentifier != window.pid,
                  app.processIdentifier != getpid() else {
                continue
            }
            _ = app.hide()
        }
    }

    @discardableResult
    public static func quitApp(_ window: WindowSnapshot) -> Bool {
        guard let app = NSRunningApplication(processIdentifier: window.pid) else {
            return false
        }
        if app.bundleIdentifier == "com.apple.finder" {
            return false
        }
        return app.terminate()
    }

    public static func activate(_ window: WindowSnapshot) {
        if let app = NSRunningApplication(processIdentifier: window.pid) {
            _ = app.activate(options: [.activateIgnoringOtherApps])
        }
        _ = perform(kAXRaiseAction as CFString, on: window.axElement)

        // A real click is what Mission Control itself expects: it dismisses the
        // overview and focuses the thumbnail's window.
        postMouseClick(at: window.center)
    }

    public static func movePointer(to window: WindowSnapshot) {
        let source = CGEventSource(stateID: .hidSystemState)
        let event = CGEvent(
            mouseEventSource: source,
            mouseType: .mouseMoved,
            mouseCursorPosition: window.center,
            mouseButton: .left
        )
        event?.post(tap: .cghidEventTap)
    }

    // MARK: - AX helpers

    public static func elementAttribute(_ element: AXUIElement, _ name: String) -> AXUIElement? {
        guard let value = WindowDiscovery.copyAttribute(element, name) else {
            return nil
        }
        guard CFGetTypeID(value) == AXUIElementGetTypeID() else {
            return nil
        }
        return (value as! AXUIElement)
    }

    @discardableResult
    private static func perform(_ action: CFString, on element: AXUIElement) -> Bool {
        _ = AXUIElementSetMessagingTimeout(element, WindowDiscovery.axMessagingTimeout)
        return AXUIElementPerformAction(element, action) == .success
    }

    private static func postMouseClick(at point: CGPoint) {
        postMouseEvent(.leftMouseDown, at: point)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) {
            postMouseEvent(.leftMouseUp, at: point)
        }
    }

    private static func postMouseEvent(_ type: CGEventType, at point: CGPoint) {
        let source = CGEventSource(stateID: .hidSystemState)
        let event = CGEvent(
            mouseEventSource: source,
            mouseType: type,
            mouseCursorPosition: point,
            mouseButton: .left
        )
        event?.post(tap: .cghidEventTap)
    }
}
