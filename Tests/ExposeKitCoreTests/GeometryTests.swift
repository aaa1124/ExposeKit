import ApplicationServices
import CoreGraphics
import XCTest
@testable import ExposeKitCore

final class GeometryTests: XCTestCase {
    func testQuartzCocoaRoundTrip() {
        let height: CGFloat = 1169
        let cocoa = CGPoint(x: 827, y: 1044)
        let quartz = ScreenGeometry.quartzPoint(fromCocoa: cocoa, mainScreenHeight: height)
        XCTAssertEqual(quartz.x, 827)
        XCTAssertEqual(quartz.y, 125)
        XCTAssertEqual(ScreenGeometry.cocoaPoint(fromQuartz: quartz, mainScreenHeight: height), cocoa)
    }

    func testCocoaRectFromQuartz() {
        let height: CGFloat = 1169
        let quartz = CGRect(x: 827, y: 125, width: 842, height: 489)
        let cocoa = ScreenGeometry.cocoaRect(fromQuartz: quartz, mainScreenHeight: height)
        XCTAssertEqual(cocoa, CGRect(x: 827, y: 555, width: 842, height: 489))
    }

    func testCloseButtonRectMatchesObservedMissionControlPlusGeometry() {
        let thumbnail = CGRect(x: 827, y: 125, width: 842, height: 489)
        XCTAssertEqual(
            ScreenGeometry.closeButtonRect(forThumbnail: thumbnail),
            CGRect(x: 810, y: 109, width: 28, height: 28)
        )
    }
}

final class SpatialNavigationTests: XCTestCase {
    private let dummy = AXUIElementCreateSystemWide()

    private func window(_ id: CGWindowID, _ rect: CGRect) -> WindowSnapshot {
        WindowSnapshot(
            id: id,
            axElement: dummy,
            pid: 1,
            frame: rect,
            title: "w\(id)",
            appName: "App",
            bundleIdentifier: nil
        )
    }

    func testPicksNearestInDirection() {
        let origin = CGPoint(x: 500, y: 500)
        let left = window(1, CGRect(x: 100, y: 450, width: 100, height: 100))
        let right = window(2, CGRect(x: 800, y: 450, width: 100, height: 100))
        let up = window(3, CGRect(x: 450, y: 100, width: 100, height: 100))
        let down = window(4, CGRect(x: 450, y: 800, width: 100, height: 100))
        let windows = [left, right, up, down]

        XCTAssertEqual(SpatialNavigation.nearestWindow(from: origin, direction: .left, windows: windows)?.id, 1)
        XCTAssertEqual(SpatialNavigation.nearestWindow(from: origin, direction: .right, windows: windows)?.id, 2)
        XCTAssertEqual(SpatialNavigation.nearestWindow(from: origin, direction: .up, windows: windows)?.id, 3)
        XCTAssertEqual(SpatialNavigation.nearestWindow(from: origin, direction: .down, windows: windows)?.id, 4)
    }

    func testPrefersStraightAheadOverFarOffAxisWindow() {
        let origin = CGPoint(x: 500, y: 500)
        // 40 pt to the right but 320 pt down: a poor "right" candidate.
        let offAxis = window(1, CGRect(x: 520, y: 800, width: 40, height: 40))
        let straight = window(2, CGRect(x: 900, y: 480, width: 40, height: 40))
        XCTAssertEqual(
            SpatialNavigation.nearestWindow(from: origin, direction: .right, windows: [offAxis, straight])?.id,
            2
        )
    }

    func testDoesNotWrapAround() {
        let origin = CGPoint(x: 500, y: 500)
        let right = window(1, CGRect(x: 800, y: 450, width: 100, height: 100))
        XCTAssertNil(SpatialNavigation.nearestWindow(from: origin, direction: .left, windows: [right]))
    }
}

final class MissionControlDetectorTests: XCTestCase {
    func testWindowManagerShieldMeansMissionControlIsOpen() {
        let windows = [
            RawWindow(
                id: 1,
                ownerName: "WindowManager",
                ownerPID: 623,
                name: "ExposeShieldWindow",
                layer: 19,
                bounds: CGRect(x: 0, y: 0, width: 1800, height: 1169),
                alpha: 1
            ),
            RawWindow(
                id: 2,
                ownerName: "Mail",
                ownerPID: 100,
                name: "Inbox",
                layer: 0,
                bounds: CGRect(x: 300, y: 200, width: 400, height: 300),
                alpha: 1
            ),
        ]
        XCTAssertTrue(MissionControlDetector.isMissionControlOpen(windows))
    }

    func testNormalDesktopIsNotMissionControl() {
        let windows = [
            RawWindow(
                id: 2,
                ownerName: "Mail",
                ownerPID: 100,
                name: "Inbox",
                layer: 0,
                bounds: CGRect(x: 300, y: 200, width: 400, height: 300),
                alpha: 1
            ),
        ]
        XCTAssertFalse(MissionControlDetector.isMissionControlOpen(windows))
    }

    /// Without Screen Recording, `kCGWindowName` is hidden. Detection must work
    /// from owner + layer alone.
    func testWindowManagerShieldLayerWithoutWindowName() {
        let windows = [
            RawWindow(
                id: 1,
                ownerName: "WindowManager",
                ownerPID: 623,
                name: "",
                layer: 19,
                bounds: CGRect(x: 0, y: 0, width: 1800, height: 1169),
                alpha: 1
            ),
        ]
        XCTAssertTrue(MissionControlDetector.isMissionControlOpen(windows))
    }

    func testWindowManagerAppIconLayerHidesDuplicateBadgesWithoutNames() {
        let windows = [
            RawWindow(
                id: 2,
                ownerName: "WindowManager",
                ownerPID: 623,
                name: "",
                layer: 17,
                bounds: CGRect(x: 700, y: 600, width: 88, height: 82),
                alpha: 1
            ),
        ]
        XCTAssertTrue(MissionControlDetector.hasSystemAppIcons(windows))
    }

    func testDockLayer18MeansMissionControlIsOpen() {
        let windows = [
            RawWindow(
                id: 1,
                ownerName: MissionControlDetector.dockLocalizedName,
                ownerPID: 400,
                name: "",
                layer: 18,
                bounds: CGRect(x: 0, y: 0, width: 1800, height: 1169),
                alpha: 1
            ),
        ]
        XCTAssertTrue(MissionControlDetector.isMissionControlOpen(windows))
    }

    func testInvisibleOrZeroBoundsWindowsAreIgnored() {
        let invisibleShield = RawWindow(
            id: 1,
            ownerName: "WindowManager",
            ownerPID: 623,
            name: "",
            layer: 19,
            bounds: CGRect(x: 0, y: 0, width: 1800, height: 1169),
            alpha: 0
        )
        let zeroBoundsShield = RawWindow(
            id: 2,
            ownerName: "WindowManager",
            ownerPID: 623,
            name: "",
            layer: 19,
            bounds: .zero,
            alpha: 1
        )
        let invisibleIcons = RawWindow(
            id: 3,
            ownerName: "WindowManager",
            ownerPID: 623,
            name: "",
            layer: 17,
            bounds: CGRect(x: 700, y: 600, width: 88, height: 82),
            alpha: 0
        )

        XCTAssertFalse(MissionControlDetector.isMissionControlOpen([invisibleShield]))
        XCTAssertFalse(MissionControlDetector.isMissionControlOpen([zeroBoundsShield]))
        XCTAssertFalse(MissionControlDetector.hasSystemAppIcons([invisibleIcons]))
    }

    func testGroupingPreferenceDomainIsDock() {
        XCTAssertEqual(MissionControlDetector.groupingPreferenceDomain, "com.apple.dock")
        XCTAssertEqual(MissionControlDetector.groupingPreferenceKey, "expose-group-apps")
    }

    func testGroupingPreferenceParsing() {
        XCTAssertTrue(MissionControlDetector.groupingValueEnabled(nil))
        XCTAssertTrue(MissionControlDetector.groupingValueEnabled(NSNumber(value: true)))
        XCTAssertFalse(MissionControlDetector.groupingValueEnabled(NSNumber(value: false)))
        XCTAssertTrue(MissionControlDetector.groupingValueEnabled("not a number"))
    }
}
