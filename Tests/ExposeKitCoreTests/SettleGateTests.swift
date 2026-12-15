import CoreGraphics
import XCTest
@testable import ExposeKitCore

final class SettleGateTests: XCTestCase {
    private let frames: [CGWindowID: CGRect] = [
        1: CGRect(x: 100, y: 100, width: 400, height: 300),
        2: CGRect(x: 600, y: 100, width: 400, height: 300),
    ]

    func testSettlesAfterStablePollsAndMinimumOpenDuration() {
        let openedAt = Date(timeIntervalSince1970: 1_000)
        var gate = SettleGate()
        gate.open(at: openedAt)

        XCTAssertFalse(gate.update(frames: frames, at: openedAt.addingTimeInterval(0.02)))
        XCTAssertFalse(gate.update(frames: frames, at: openedAt.addingTimeInterval(0.07)))
        XCTAssertFalse(gate.isSettled)
        _ = gate.update(frames: frames, at: openedAt.addingTimeInterval(0.16))
        XCTAssertTrue(gate.isSettled)
    }

    func testMovingAfterSettledDismissesAndHonorsSuppression() {
        let openedAt = Date(timeIntervalSince1970: 2_000)
        var gate = SettleGate()
        gate.open(at: openedAt)
        _ = gate.update(frames: frames, at: openedAt.addingTimeInterval(0.02))
        _ = gate.update(frames: frames, at: openedAt.addingTimeInterval(0.07))
        _ = gate.update(frames: frames, at: openedAt.addingTimeInterval(0.16))
        XCTAssertTrue(gate.isSettled)

        let movedAt = openedAt.addingTimeInterval(0.20)
        let movedFrames: [CGWindowID: CGRect] = [
            1: CGRect(x: 100, y: 120, width: 400, height: 300),
        ]
        XCTAssertTrue(gate.update(frames: movedFrames, at: movedAt))
        XCTAssertFalse(gate.isSettled)

        XCTAssertFalse(gate.update(frames: movedFrames, at: movedAt.addingTimeInterval(0.01)))
        XCTAssertFalse(gate.update(frames: movedFrames, at: movedAt.addingTimeInterval(0.02)))
        // Two stable polls have elapsed, but the 0.25 s suppression window has not.
        XCTAssertFalse(gate.isSettled)
        _ = gate.update(frames: movedFrames, at: movedAt.addingTimeInterval(0.26))
        XCTAssertTrue(gate.isSettled)
    }

    func testEmptyFramesNeverSettle() {
        let openedAt = Date(timeIntervalSince1970: 3_000)
        var gate = SettleGate()
        gate.open(at: openedAt)
        for offset in stride(from: 0.0, through: 1.0, by: 0.05) {
            XCTAssertFalse(gate.update(frames: [:], at: openedAt.addingTimeInterval(offset)))
        }
        XCTAssertFalse(gate.isSettled)
    }

    func testExplicitDismissSuppressesOverlay() {
        let openedAt = Date(timeIntervalSince1970: 4_000)
        var gate = SettleGate()
        gate.open(at: openedAt)
        _ = gate.update(frames: frames, at: openedAt.addingTimeInterval(0.02))
        _ = gate.update(frames: frames, at: openedAt.addingTimeInterval(0.07))
        _ = gate.update(frames: frames, at: openedAt.addingTimeInterval(0.16))
        XCTAssertTrue(gate.isSettled)

        gate.dismiss(at: openedAt.addingTimeInterval(0.20))
        XCTAssertFalse(gate.isSettled)
        XCTAssertFalse(gate.update(frames: frames, at: openedAt.addingTimeInterval(0.21)))
        XCTAssertFalse(gate.update(frames: frames, at: openedAt.addingTimeInterval(0.22)))
        XCTAssertFalse(gate.isSettled)
        _ = gate.update(frames: frames, at: openedAt.addingTimeInterval(0.46))
        XCTAssertTrue(gate.isSettled)
    }
}
