import AppKit
import CoreGraphics
import ExposeKitCore
import Foundation
import os

@MainActor
final class MissionControlMonitor: EventTapDelegate {
    private static let log = Logger(subsystem: "io.github.exposekit.ExposeKit", category: "Monitor")

    private enum Key {
        static let returnKey: CGKeyCode = 36
        static let numpadEnter: CGKeyCode = 76
        static let escape: CGKeyCode = 53
        static let left: CGKeyCode = 123
        static let right: CGKeyCode = 124
        static let down: CGKeyCode = 125
        static let up: CGKeyCode = 126
    }

    private let settings: SettingsStore
    private let closeButtonOverlay: CloseButtonOverlayController
    private let appIconOverlay: AppIconOverlayController
    private let eventTap = EventTapController()
    private var generation = 0
    private var gate = SettleGate()
    private var overlayWatchdog = OverlayVisibilityWatchdog()
    private var workspaceObservers: [NSObjectProtocol] = []
    private var defaultObservers: [NSObjectProtocol] = []
    private var nextEventTapAttempt = Date.distantPast
    private var pendingMiddleClickTarget: WindowSnapshot?

    private(set) var windows: [WindowSnapshot] = []
    private(set) var hoveredWindow: WindowSnapshot?
    private(set) var isMissionControlOpen = false
    private(set) var lastSnapshotWindows: [WindowSnapshot] = []
    private(set) var lastSnapshotAt: Date?

    private var isSettled: Bool {
        gate.isSettled
    }

    var isEventTapRunning: Bool {
        eventTap.isRunning
    }

    init(
        settings: SettingsStore,
        closeButtonOverlay: CloseButtonOverlayController,
        appIconOverlay: AppIconOverlayController
    ) {
        self.settings = settings
        self.closeButtonOverlay = closeButtonOverlay
        self.appIconOverlay = appIconOverlay
        eventTap.delegate = self
    }

    func start() {
        startObservingSystemChanges()
        schedule(after: 0)
    }

    func stop() {
        stopObservingSystemChanges()
        generation += 1
        eventTap.stop()
        closeButtonOverlay.teardown()
        appIconOverlay.hide()
        WindowDiscovery.invalidateCache()
        windows = []
        hoveredWindow = nil
        pendingMiddleClickTarget = nil
        isMissionControlOpen = false
        gate.reset()
        overlayWatchdog.resetSession()
        nextEventTapAttempt = .distantPast
        lastSnapshotWindows = []
        lastSnapshotAt = nil
    }

    func refreshNow() {
        schedule(after: 0)
    }

    private func startObservingSystemChanges() {
        guard workspaceObservers.isEmpty && defaultObservers.isEmpty else {
            return
        }
        let workspaceCenter = NSWorkspace.shared.notificationCenter
        workspaceObservers.append(
            workspaceCenter.addObserver(
                forName: NSWorkspace.activeSpaceDidChangeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.handleSystemEnvironmentChange(reason: "active space change")
                }
            }
        )
        workspaceObservers.append(
            workspaceCenter.addObserver(
                forName: NSWorkspace.didWakeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.handleSystemEnvironmentChange(reason: "wake")
                }
            }
        )
        defaultObservers.append(
            NotificationCenter.default.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.handleSystemEnvironmentChange(reason: "screen parameters change")
                }
            }
        )
    }

    private func stopObservingSystemChanges() {
        let workspaceCenter = NSWorkspace.shared.notificationCenter
        for observer in workspaceObservers {
            workspaceCenter.removeObserver(observer)
        }
        workspaceObservers.removeAll()

        for observer in defaultObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        defaultObservers.removeAll()
    }

    private func handleSystemEnvironmentChange(reason: String) {
        DebugLog.write("overlay teardown due to \(reason)")
        closeButtonOverlay.teardown()
        appIconOverlay.hide()
        overlayWatchdog.resetVisibility()
    }

    private func schedule(after delay: TimeInterval) {
        generation += 1
        let expected = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.generation == expected else {
                return
            }
            self.poll()
        }
    }

    private func poll() {
        guard Permissions.isAccessibilityTrusted else {
            eventTap.stop()
            closeButtonOverlay.teardown()
            appIconOverlay.hide()
            WindowDiscovery.invalidateCache()
            windows = []
            hoveredWindow = nil
            pendingMiddleClickTarget = nil
            isMissionControlOpen = false
            gate.reset()
            overlayWatchdog.resetSession()
            nextEventTapAttempt = .distantPast
            schedule(after: 5)
            return
        }

        let now = Date()
        let raw = WindowDiscovery.rawWindows()
        guard MissionControlDetector.isMissionControlOpen(raw) else {
            if isMissionControlOpen {
                Self.log.info("Mission Control closed")
            }
            eventTap.stop()
            closeButtonOverlay.teardown()
            appIconOverlay.hide()
            WindowDiscovery.invalidateCache()
            windows = []
            hoveredWindow = nil
            pendingMiddleClickTarget = nil
            isMissionControlOpen = false
            gate.reset()
            overlayWatchdog.resetSession()
            nextEventTapAttempt = .distantPast
            schedule(after: 0.5)
            return
        }

        if !isMissionControlOpen {
            Self.log.info("Mission Control opened")
            let windowManager = raw
                .filter { $0.ownerName == "WindowManager" }
                .map { "layer=\($0.layer) name=\($0.name.isEmpty ? "<hidden>" : $0.name) bounds=\($0.bounds)" }
                .joined(separator: " | ")
            DebugLog.write("MC open; WindowManager: \(windowManager)")
            closeButtonOverlay.teardown()
            overlayWatchdog.resetSession()
            gate.open(at: now)
            nextEventTapAttempt = .distantPast
            pendingMiddleClickTarget = nil
        }
        isMissionControlOpen = true

        windows = WindowDiscovery.capture(rawWindows: raw)
        lastSnapshotWindows = windows
        lastSnapshotAt = now
        DebugLog.write("captured \(windows.count) windows, tap=\(eventTap.isRunning)")

        // Mission Control animates thumbnails into place. Suppress the overlay
        // until the captured frames have been stable for two polls, otherwise a
        // close button flashes at the wrong corner during the animation.
        let frames = Dictionary(
            windows.map { ($0.id, $0.frame) },
            uniquingKeysWith: { first, _ in first }
        )
        let movedAfterSettle = gate.update(frames: frames, at: now)
        if movedAfterSettle {
            // A settled layout moved again: Mission Control is dismissing or
            // switching Spaces. Drop the overlay at once instead of dragging
            // the close button along with the animating thumbnails.
            DebugLog.write("overlay dismissed")
            hideOverlays()
            overlayWatchdog.resetVisibility()
            hoveredWindow = nil
            pendingMiddleClickTarget = nil
        }

        if !eventTap.isRunning && now >= nextEventTapAttempt {
            if !eventTap.start() {
                nextEventTapAttempt = now.addingTimeInterval(2.0)
            }
        }

        if isSettled {
            let mousePoint = currentQuartzMousePoint()
            var recoveryTarget: WindowSnapshot?
            if overlayWatchdog.shouldRecover(
                expectedWindowID: closeButtonOverlay.windowID,
                shownAt: closeButtonOverlay.shownAt,
                in: raw,
                at: now
            ) {
                let diagnostics = closeButtonOverlay.diagnosticSummary()
                Self.log.warning("Close button overlay missing from on-screen window list; recreating panel (\(diagnostics, privacy: .public))")
                DebugLog.write("overlay watchdog recovery: \(diagnostics)")
                if let current = closeButtonOverlay.target,
                   closeButtonOverlay.contains(quartzPoint: mousePoint),
                   let refreshed = windows.first(where: { $0.id == current.id && $0.pid == current.pid }) {
                    recoveryTarget = refreshed
                }
                closeButtonOverlay.teardown()
            }
            updateHover(at: mousePoint, fallbackTarget: recoveryTarget)
        } else {
            closeButtonOverlay.hide()
            overlayWatchdog.resetVisibility()
            hoveredWindow = nil
        }
        appIconOverlay.update(
            windows: windows,
            systemHasIcons: MissionControlDetector.hasSystemAppIcons(raw),
            groupingEnabled: MissionControlDetector.groupingEnabled(),
            enabled: settings.showAppIcons && isSettled
        )
        schedule(after: 0.05)
    }

    private func currentQuartzMousePoint() -> CGPoint {
        ScreenGeometry.quartzPoint(
            fromCocoa: NSEvent.mouseLocation,
            mainScreenHeight: ScreenGeometry.mainScreenHeight
        )
    }

    private func updateHover(at point: CGPoint, fallbackTarget: WindowSnapshot? = nil) {
        var target: WindowSnapshot?

        if let underPointer = WindowActions.window(under: point, in: windows) {
            target = underPointer
        } else if let current = closeButtonOverlay.target,
                  closeButtonOverlay.contains(quartzPoint: point) {
            // The close button intentionally straddles the thumbnail's top-left
            // corner, so keep it alive while the pointer is on the button.
            target = current
        } else if let fallbackTarget {
            target = fallbackTarget
        }

        hoveredWindow = target

        guard settings.closeButtonEnabled, let target else {
            closeButtonOverlay.hide()
            overlayWatchdog.resetVisibility()
            return
        }

        closeButtonOverlay.show(for: target)
        closeButtonOverlay.updateHover(quartzPoint: point)
    }

    private func hideOverlays() {
        closeButtonOverlay.hide()
        appIconOverlay.hide()
    }

    /// Hide the overlays and re-arm the settle gate. Called whenever Mission
    /// Control starts moving or dismissing so the close button disappears
    /// immediately instead of tracking the closing animation.
    private func dismissOverlay() {
        DebugLog.write("overlay dismissed")
        gate.dismiss(at: Date())
        hideOverlays()
        overlayWatchdog.resetVisibility()
        hoveredWindow = nil
        pendingMiddleClickTarget = nil
    }

    private func afterAction(refreshDelay: TimeInterval = 0.1) {
        dismissOverlay()
        schedule(after: refreshDelay)
    }

    // MARK: - Asynchronous actions

    private func closeWindow(_ target: WindowSnapshot, label: String) {
        dismissOverlay()
        Task { @MainActor [weak self] in
            let closed = WindowActions.close(target)
            DebugLog.write("\(label) result=\(closed)")
            if !closed {
                NSSound.beep()
            }
            self?.afterAction()
        }
    }

    private func closeAllWindows(_ target: WindowSnapshot) {
        dismissOverlay()
        let snapshot = windows
        Task { @MainActor [weak self] in
            await WindowActions.closeAll(target, from: snapshot)
            self?.afterAction(refreshDelay: 0.2)
        }
    }

    private func activateWindow(_ target: WindowSnapshot) {
        dismissOverlay()
        Task { @MainActor [weak self] in
            WindowActions.activate(target)
            self?.afterAction(refreshDelay: 0.2)
        }
    }

    private func performAction(
        refreshDelay: TimeInterval = 0.1,
        _ action: @escaping @MainActor () -> Bool
    ) {
        dismissOverlay()
        Task { @MainActor [weak self] in
            let succeeded = action()
            if !succeeded {
                NSSound.beep()
            }
            self?.afterAction(refreshDelay: refreshDelay)
        }
    }

    // MARK: - EventTapDelegate

    func eventTapDidMoveMouse(to quartzPoint: CGPoint) {
        guard isSettled else {
            return
        }
        updateHover(at: quartzPoint)
    }

    func eventTapDidPressCloseButton(at quartzPoint: CGPoint) -> Bool {
        guard isSettled,
              settings.closeButtonEnabled,
              closeButtonOverlay.target != nil,
              closeButtonOverlay.contains(quartzPoint: quartzPoint) else {
            return false
        }
        return true
    }

    func eventTapDidReleaseCloseButton(at quartzPoint: CGPoint) {
        guard isSettled,
              settings.closeButtonEnabled,
              let target = closeButtonOverlay.target,
              closeButtonOverlay.contains(quartzPoint: quartzPoint) else {
            return
        }

        DebugLog.write("close click target=\(target.id) frame=\(target.frame)")
        closeWindow(target, label: "close click")
    }

    func eventTapDidClick(at quartzPoint: CGPoint) {
        guard isSettled else {
            return
        }
        // Any click that did not start on the close button either activates a
        // window (dismissing the overview) or changes the layout. Drop the
        // button before Mission Control starts its closing animation.
        dismissOverlay()
    }

    func eventTapDidPressMiddleClick(at quartzPoint: CGPoint) -> Bool {
        guard isSettled,
              settings.middleClickEnabled,
              let target = WindowActions.window(under: quartzPoint, in: windows) else {
            pendingMiddleClickTarget = nil
            return false
        }
        pendingMiddleClickTarget = target
        return true
    }

    func eventTapDidReleaseMiddleClick(at quartzPoint: CGPoint) {
        guard let target = pendingMiddleClickTarget else {
            return
        }
        pendingMiddleClickTarget = nil
        guard isSettled, target.frame.contains(quartzPoint) else {
            return
        }
        DebugLog.write("middle click target=\(target.id) frame=\(target.frame)")
        closeWindow(target, label: "middle click")
    }

    func eventTapDidPressKey(
        code: CGKeyCode,
        characters: String,
        flags: CGEventFlags,
        isRepeat: Bool
    ) -> Bool {
        // Let Mission Control's opening animation finish before acting on a
        // stale thumbnail layout. Escape always passes through.
        if !isSettled, code != Key.escape {
            return false
        }

        let modifiers = flags.intersection([.maskCommand, .maskAlternate, .maskControl, .maskShift])

        if code == Key.escape {
            dismissOverlay()
            return false
        }

        let target = hoveredWindow ?? WindowActions.window(underMouseIn: windows)

        switch code {
        case Key.left, Key.right, Key.up, Key.down:
            guard settings.arrowNavigationEnabled, modifiers.isEmpty else {
                return false
            }
            let direction: ArrowDirection
            switch code {
            case Key.left: direction = .left
            case Key.right: direction = .right
            case Key.up: direction = .up
            default: direction = .down
            }
            let origin = target?.center ?? currentQuartzMousePoint()
            let candidates = target.map { current in
                windows.filter { $0.id != current.id }
            } ?? windows
            guard let next = SpatialNavigation.nearestWindow(
                from: origin,
                direction: direction,
                windows: candidates
            ) else {
                return false
            }
            WindowActions.movePointer(to: next)
            updateHover(at: next.center)
            return true

        case Key.returnKey, Key.numpadEnter:
            guard modifiers.isEmpty else {
                return false
            }
            guard let target else {
                NSSound.beep()
                return true
            }
            activateWindow(target)
            return true

        default:
            break
        }

        if isRepeat {
            return false
        }

        let character = characters.lowercased()
        switch (character, modifiers) {
        case ("w", [.maskCommand]):
            guard settings.closeWindowHotKeyEnabled else {
                return false
            }
            guard let target else {
                NSSound.beep()
                return true
            }
            closeWindow(target, label: "close window")
            return true

        case ("w", [.maskCommand, .maskAlternate]):
            guard settings.closeAllWindowsHotKeyEnabled else {
                return false
            }
            guard let target else {
                NSSound.beep()
                return true
            }
            closeAllWindows(target)
            return true

        case ("h", [.maskCommand]):
            guard settings.hideAppHotKeyEnabled else {
                return false
            }
            guard let target else {
                NSSound.beep()
                return true
            }
            performAction {
                WindowActions.hideApp(target)
            }
            return true

        case ("h", [.maskCommand, .maskAlternate]):
            guard settings.hideOtherAppsHotKeyEnabled else {
                return false
            }
            guard let target else {
                NSSound.beep()
                return true
            }
            performAction {
                WindowActions.hideOthers(target)
                return true
            }
            return true

        case ("q", [.maskCommand]):
            guard settings.quitAppHotKeyEnabled else {
                return false
            }
            guard let target else {
                NSSound.beep()
                return true
            }
            performAction {
                WindowActions.quitApp(target)
            }
            return true

        case ("m", [.maskCommand]):
            guard settings.minimizeWindowHotKeyEnabled else {
                return false
            }
            guard let target else {
                NSSound.beep()
                return true
            }
            performAction {
                WindowActions.minimize(target)
            }
            return true

        default:
            return false
        }
    }
}
