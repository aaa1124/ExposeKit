import CoreGraphics
import Foundation
import XCTest
@testable import ExposeKitCore

final class OverlayVisibilityWatchdogTests: XCTestCase {
    private func rawWindow(
        id: CGWindowID = 104,
        alpha: Double = 1.0,
        bounds: CGRect = CGRect(x: 0, y: 377, width: 28, height: 28)
    ) -> RawWindow {
        RawWindow(
            id: id,
            ownerName: "ExposeKit",
            ownerPID: 1234,
            name: "",
            layer: 1000,
            bounds: bounds,
            alpha: alpha
        )
    }

    func testPresentWindowNeverTriggersRecovery() {
        let shownAt = Date(timeIntervalSince1970: 1_000)
        var watchdog = OverlayVisibilityWatchdog()
        let windows = [rawWindow(id: 104)]

        for offset in stride(from: 0.0, through: 1.0, by: 0.05) {
            XCTAssertFalse(
                watchdog.shouldRecover(
                    expectedWindowID: 104,
                    shownAt: shownAt,
                    in: windows,
                    at: shownAt.addingTimeInterval(offset)
                )
            )
        }
        XCTAssertEqual(watchdog.missingPolls, 0)
        XCTAssertEqual(watchdog.recoveriesInSession, 0)
    }

    func testMissingWindowRequiresMinimumDurationAndConsecutivePolls() {
        let shownAt = Date(timeIntervalSince1970: 2_000)
        var watchdog = OverlayVisibilityWatchdog()
        let other = [rawWindow(id: 999)]

        // Before 0.10 s has elapsed, missing polls are ignored to allow commit flush.
        XCTAssertFalse(
            watchdog.shouldRecover(
                expectedWindowID: 104,
                shownAt: shownAt,
                in: other,
                at: shownAt.addingTimeInterval(0.05)
            )
        )
        XCTAssertEqual(watchdog.missingPolls, 0)

        // First missing poll after duration records miss without recovering yet.
        XCTAssertFalse(
            watchdog.shouldRecover(
                expectedWindowID: 104,
                shownAt: shownAt,
                in: other,
                at: shownAt.addingTimeInterval(0.10)
            )
        )
        XCTAssertEqual(watchdog.missingPolls, 1)

        // Second consecutive missing poll after duration triggers recovery.
        XCTAssertTrue(
            watchdog.shouldRecover(
                expectedWindowID: 104,
                shownAt: shownAt,
                in: other,
                at: shownAt.addingTimeInterval(0.15)
            )
        )
        XCTAssertEqual(watchdog.recoveriesInSession, 1)
        XCTAssertEqual(watchdog.missingPolls, 0)
    }

    func testRecoveryIsCappedPerSessionUntilResetSession() {
        let shownAt = Date(timeIntervalSince1970: 3_000)
        var watchdog = OverlayVisibilityWatchdog()

        XCTAssertFalse(watchdog.shouldRecover(expectedWindowID: 104, shownAt: shownAt, in: [], at: shownAt.addingTimeInterval(0.12)))
        XCTAssertTrue(watchdog.shouldRecover(expectedWindowID: 104, shownAt: shownAt, in: [], at: shownAt.addingTimeInterval(0.17)))

        // Further missing polls for a recreated panel in the same session do not loop.
        let recreatedAt = shownAt.addingTimeInterval(0.20)
        XCTAssertFalse(watchdog.shouldRecover(expectedWindowID: 205, shownAt: recreatedAt, in: [], at: recreatedAt.addingTimeInterval(0.15)))
        XCTAssertFalse(watchdog.shouldRecover(expectedWindowID: 205, shownAt: recreatedAt, in: [], at: recreatedAt.addingTimeInterval(0.20)))
        XCTAssertEqual(watchdog.recoveriesInSession, 1)

        // resetVisibility preserves the session cap.
        watchdog.resetVisibility()
        XCTAssertEqual(watchdog.recoveriesInSession, 1)

        // resetSession allows recovery again in the next Mission Control session.
        watchdog.resetSession()
        XCTAssertEqual(watchdog.recoveriesInSession, 0)
        XCTAssertFalse(watchdog.shouldRecover(expectedWindowID: 306, shownAt: recreatedAt, in: [], at: recreatedAt.addingTimeInterval(0.30)))
        XCTAssertTrue(watchdog.shouldRecover(expectedWindowID: 306, shownAt: recreatedAt, in: [], at: recreatedAt.addingTimeInterval(0.35)))
    }

    func testTransparentOrDegenerateWindowCountsAsMissing() {
        let shownAt = Date(timeIntervalSince1970: 4_000)
        var watchdog = OverlayVisibilityWatchdog()

        let transparent = [rawWindow(id: 104, alpha: 0.0)]
        let zeroSize = [rawWindow(id: 104, bounds: CGRect(x: 0, y: 0, width: 0, height: 28))]

        XCTAssertFalse(watchdog.shouldRecover(expectedWindowID: 104, shownAt: shownAt, in: transparent, at: shownAt.addingTimeInterval(0.12)))
        XCTAssertTrue(watchdog.shouldRecover(expectedWindowID: 104, shownAt: shownAt, in: zeroSize, at: shownAt.addingTimeInterval(0.17)))
    }

    func testSwitchingWindowIDOrNilOrReappearanceResetsMissingPolls() {
        let shownAt = Date(timeIntervalSince1970: 5_000)
        var watchdog = OverlayVisibilityWatchdog()

        // Accumulate one missing poll on 104, then reappear.
        XCTAssertFalse(watchdog.shouldRecover(expectedWindowID: 104, shownAt: shownAt, in: [], at: shownAt.addingTimeInterval(0.12)))
        XCTAssertEqual(watchdog.missingPolls, 1)
        XCTAssertFalse(watchdog.shouldRecover(expectedWindowID: 104, shownAt: shownAt, in: [rawWindow(id: 104)], at: shownAt.addingTimeInterval(0.17)))
        XCTAssertEqual(watchdog.missingPolls, 0)

        // Switching expected window ID resets the streak.
        XCTAssertFalse(watchdog.shouldRecover(expectedWindowID: 104, shownAt: shownAt, in: [], at: shownAt.addingTimeInterval(0.22)))
        XCTAssertEqual(watchdog.missingPolls, 1)
        XCTAssertFalse(watchdog.shouldRecover(expectedWindowID: 205, shownAt: shownAt, in: [], at: shownAt.addingTimeInterval(0.27)))
        XCTAssertEqual(watchdog.missingPolls, 1)

        // nil inputs reset the streak.
        XCTAssertFalse(watchdog.shouldRecover(expectedWindowID: nil, shownAt: shownAt, in: [], at: shownAt.addingTimeInterval(0.32)))
        XCTAssertEqual(watchdog.missingPolls, 0)
        XCTAssertFalse(watchdog.shouldRecover(expectedWindowID: 205, shownAt: nil, in: [], at: shownAt.addingTimeInterval(0.37)))
        XCTAssertEqual(watchdog.missingPolls, 0)
    }
}
