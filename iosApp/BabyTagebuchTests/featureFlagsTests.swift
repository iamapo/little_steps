import XCTest
@testable import BabyTagebuch

@MainActor
final class FeatureFlagsTests: XCTestCase {
    private let defaults = UserDefaults(suiteName: "FeatureFlagsTests") ?? .standard

    override func setUp() {
        defaults.removePersistentDomain(forName: "FeatureFlagsTests")
    }

    func testOverrideWinsOutsideAppStore() {
        let flags = FeatureFlags(defaults: defaults, channel: .testFlight)
        XCTAssertTrue(flags.isEnabled(.memoryBook))
        flags.setEnabled(false, for: .memoryBook)
        XCTAssertFalse(FeatureFlags(defaults: defaults, channel: .testFlight).isEnabled(.memoryBook))
        flags.resetOverrides()
        XCTAssertTrue(flags.isEnabled(.memoryBook))
    }

    func testAppStoreIgnoresLeftoverOverrides() {
        FeatureFlags(defaults: defaults, channel: .debug).setEnabled(true, for: .memoryBook)
        let flags = FeatureFlags(defaults: defaults, channel: .appStore)
        XCTAssertFalse(flags.isEnabled(.memoryBook))
        XCTAssertFalse(flags.isDeveloperMenuAvailable)
    }
}
