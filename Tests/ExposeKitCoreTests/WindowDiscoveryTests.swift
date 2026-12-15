import CoreGraphics
import XCTest
@testable import ExposeKitCore

final class WindowDiscoveryTests: XCTestCase {
    private func window(
        layer: Int = 0,
        owner: String = "Safari",
        pid: pid_t = 4242,
        bounds: CGRect = CGRect(x: 100, y: 100, width: 400, height: 300),
        alpha: Double = 1
    ) -> RawWindow {
        RawWindow(
            id: 1,
            ownerName: owner,
            ownerPID: pid,
            name: "Example",
            layer: layer,
            bounds: bounds,
            alpha: alpha
        )
    }

    func testNormalWindowIsCandidate() {
        XCTAssertTrue(WindowDiscovery.isCandidateWindow(window(), bundleIdentifier: "com.apple.Safari"))
    }

    func testNonZeroLayerIsRejected() {
        XCTAssertFalse(WindowDiscovery.isCandidateWindow(window(layer: 1), bundleIdentifier: nil))
    }

    func testTinyWindowIsRejected() {
        let narrow = CGRect(x: 0, y: 0, width: 23, height: 100)
        let short = CGRect(x: 0, y: 0, width: 100, height: 23)
        let minimum = CGRect(x: 0, y: 0, width: 24, height: 24)
        XCTAssertFalse(WindowDiscovery.isCandidateWindow(window(bounds: narrow), bundleIdentifier: nil))
        XCTAssertFalse(WindowDiscovery.isCandidateWindow(window(bounds: short), bundleIdentifier: nil))
        XCTAssertTrue(WindowDiscovery.isCandidateWindow(window(bounds: minimum), bundleIdentifier: nil))
    }

    func testTransparentWindowIsRejected() {
        XCTAssertFalse(WindowDiscovery.isCandidateWindow(window(alpha: 0.01), bundleIdentifier: nil))
        XCTAssertTrue(WindowDiscovery.isCandidateWindow(window(alpha: 0.02), bundleIdentifier: nil))
    }

    func testOwnProcessAndSystemOwnersAreRejected() {
        XCTAssertFalse(WindowDiscovery.isCandidateWindow(window(pid: getpid()), bundleIdentifier: nil))
        XCTAssertFalse(WindowDiscovery.isCandidateWindow(window(owner: "Dock"), bundleIdentifier: nil))
    }

    func testSystemBundleIdentifierIsRejectedRegardlessOfLocalizedOwnerName() {
        XCTAssertFalse(
            WindowDiscovery.isCandidateWindow(
                window(owner: "Lokalisiertes Dock"),
                bundleIdentifier: "com.apple.dock"
            )
        )
        XCTAssertFalse(
            WindowDiscovery.isCandidateWindow(
                window(owner: "Lokalisiertes Dock"),
                bundleIdentifier: "COM.APPLE.DOCK"
            )
        )
    }
}
