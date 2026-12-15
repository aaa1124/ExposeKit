import XCTest
@testable import ExposeKitCore

final class PermissionGuidanceTests: XCTestCase {
    private func version(_ major: Int, _ minor: Int, _ patch: Int = 0) -> OperatingSystemVersion {
        OperatingSystemVersion(majorVersion: major, minorVersion: minor, patchVersion: patch)
    }

    func testVenturaThroughTahoeUseAccessibilityPane() {
        for version in [version(13, 0), version(14, 5), version(26, 0), version(26, 12, 9)] {
            let guidance = PermissionGuidance.forVersion(version)
            XCTAssertEqual(guidance.flow, .accessibilityPane)
            XCTAssertEqual(guidance.permissionName, "Accessibility")
            XCTAssertEqual(guidance.settingsPath, "System Settings → Privacy & Security → Accessibility")
            XCTAssertEqual(guidance.openButtonTitle, "Open Accessibility Settings")
            XCTAssertFalse(guidance.requiresManualAdd)
            XCTAssertNil(guidance.note)
        }
    }

    func testMacOS27Through272UseDeviceControlPane() {
        for version in [version(27, 0), version(27, 2, 9)] {
            let guidance = PermissionGuidance.forVersion(version)
            XCTAssertEqual(guidance.flow, .deviceControlPane)
            XCTAssertEqual(guidance.permissionName, "Device Control and Data Access")
            XCTAssertEqual(guidance.settingsPath, "System Settings → Privacy & Security → Device Control and Data Access")
            XCTAssertFalse(guidance.requiresManualAdd)
            XCTAssertNil(guidance.note)
        }
    }

    func testMacOS273AndLaterUseManualOverrideFlow() {
        for version in [version(27, 3), version(27, 3, 1), version(27, 9), version(28, 0)] {
            let guidance = PermissionGuidance.forVersion(version)
            XCTAssertEqual(guidance.flow, .systemAndAppProtectionOverride)
            XCTAssertEqual(guidance.permissionName, "System & App Protection Override")
            XCTAssertEqual(guidance.settingsPath, "System Settings → Privacy & Security → System & App Protection Override")
            XCTAssertTrue(guidance.requiresManualAdd)
            XCTAssertNotNil(guidance.note)
            let steps = guidance.steps.joined(separator: " ")
            XCTAssertTrue(steps.contains("+"))
            XCTAssertTrue(steps.contains("Override System Protections"))
            XCTAssertTrue(steps.contains("Allow System & App Protection Override"))
            XCTAssertTrue(steps.contains("Check Again"))
        }
    }

    func testCurrentGuidanceMatchesRunningSystem() {
        let running = ProcessInfo.processInfo.operatingSystemVersion
        XCTAssertEqual(PermissionGuidance.current, PermissionGuidance.forVersion(running))
    }
}
