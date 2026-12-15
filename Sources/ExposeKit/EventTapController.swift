import AppKit
@preconcurrency import CoreFoundation
import CoreGraphics
import Foundation
import os

@MainActor
protocol EventTapDelegate: AnyObject {
    func eventTapDidMoveMouse(to quartzPoint: CGPoint)
    func eventTapDidPressCloseButton(at quartzPoint: CGPoint) -> Bool
    func eventTapDidReleaseCloseButton(at quartzPoint: CGPoint)
    func eventTapDidPressMiddleClick(at quartzPoint: CGPoint) -> Bool
    func eventTapDidReleaseMiddleClick(at quartzPoint: CGPoint)
    func eventTapDidClick(at quartzPoint: CGPoint)
    func eventTapDidPressKey(
        code: CGKeyCode,
        characters: String,
        flags: CGEventFlags,
        isRepeat: Bool
    ) -> Bool
}

@MainActor
final class EventTapController {
    private static let log = Logger(subsystem: "io.github.exposekit.ExposeKit", category: "EventTap")

    weak var delegate: EventTapDelegate?
    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private(set) var isRunning = false
    private var leftMouseDownOnCloseButton = false
    private var middleMouseDownHandled = false

    deinit {
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let runLoopSource {
            CFRunLoopSourceInvalidate(runLoopSource)
        }
    }

    @discardableResult
    func start() -> Bool {
        guard !isRunning else {
            return true
        }
        DebugLog.write("event tap start ax=\(AXIsProcessTrusted()) listen=\(CGPreflightListenEventAccess()) post=\(CGPreflightPostEventAccess())")

        let mask: CGEventMask =
            (1 << CGEventType.leftMouseDown.rawValue) |
            (1 << CGEventType.leftMouseUp.rawValue) |
            (1 << CGEventType.otherMouseDown.rawValue) |
            (1 << CGEventType.otherMouseUp.rawValue) |
            (1 << CGEventType.keyDown.rawValue) |
            (1 << CGEventType.mouseMoved.rawValue)

        let callback: CGEventTapCallBack = { proxy, type, event, userInfo in
            guard let userInfo else {
                return Unmanaged.passUnretained(event)
            }
            let controller = Unmanaged<EventTapController>
                .fromOpaque(userInfo)
                .takeUnretainedValue()
            return controller.handle(proxy: proxy, type: type, event: event)
        }

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            Self.log.error("Could not create event tap. Accessibility/Input Monitoring may be missing.")
            DebugLog.write("event tap create FAILED")
            return false
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.tap = tap
        self.runLoopSource = source
        leftMouseDownOnCloseButton = false
        middleMouseDownHandled = false
        isRunning = true
        DebugLog.write("event tap installed")
        return true
    }

    func stop() {
        guard isRunning else {
            return
        }
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
            CFRunLoopSourceInvalidate(runLoopSource)
        }
        tap = nil
        runLoopSource = nil
        leftMouseDownOnCloseButton = false
        middleMouseDownHandled = false
        isRunning = false
    }

    private func handle(
        proxy: CGEventTapProxy,
        type: CGEventType,
        event: CGEvent
    ) -> Unmanaged<CGEvent>? {
        switch type {
        case .mouseMoved:
            delegate?.eventTapDidMoveMouse(to: event.location)
            return Unmanaged.passUnretained(event)

        case .leftMouseDown:
            if delegate?.eventTapDidPressCloseButton(at: event.location) == true {
                leftMouseDownOnCloseButton = true
                return nil
            }
            leftMouseDownOnCloseButton = false
            return Unmanaged.passUnretained(event)

        case .leftMouseUp:
            if leftMouseDownOnCloseButton {
                leftMouseDownOnCloseButton = false
                delegate?.eventTapDidReleaseCloseButton(at: event.location)
                return nil
            }
            delegate?.eventTapDidClick(at: event.location)
            return Unmanaged.passUnretained(event)

        case .otherMouseDown:
            let button = event.getIntegerValueField(.mouseEventButtonNumber)
            guard button == 2 else {
                return Unmanaged.passUnretained(event)
            }
            if delegate?.eventTapDidPressMiddleClick(at: event.location) == true {
                middleMouseDownHandled = true
                return nil
            }
            middleMouseDownHandled = false
            return Unmanaged.passUnretained(event)

        case .otherMouseUp:
            let button = event.getIntegerValueField(.mouseEventButtonNumber)
            if button == 2, middleMouseDownHandled {
                middleMouseDownHandled = false
                delegate?.eventTapDidReleaseMiddleClick(at: event.location)
                return nil
            }
            return Unmanaged.passUnretained(event)

        case .keyDown:
            let code = CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode))
            let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
            let characters = NSEvent(cgEvent: event)?.charactersIgnoringModifiers ?? ""
            if delegate?.eventTapDidPressKey(
                code: code,
                characters: characters,
                flags: event.flags,
                isRepeat: isRepeat
            ) == true {
                return nil
            }
            return Unmanaged.passUnretained(event)

        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            leftMouseDownOnCloseButton = false
            middleMouseDownHandled = false
            if let tap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passUnretained(event)

        default:
            return Unmanaged.passUnretained(event)
        }
    }
}
