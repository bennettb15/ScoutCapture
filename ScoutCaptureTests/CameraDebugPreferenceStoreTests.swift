import XCTest
@testable import ScoutCapture

final class CameraDebugPreferenceStoreTests: XCTestCase {
    func testExistingDebugPreferenceKeySurvivesAdapter() throws {
        let suiteName = "CameraDebugPreference-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = UserDefaultsCameraDebugPreferenceStore(userDefaults: defaults)

        XCTAssertFalse(store.isEnabled)
        store.setEnabled(true)
        XCTAssertTrue(defaults.bool(forKey: "scout.debug.enabled.v1"))
        XCTAssertTrue(store.isEnabled)
        store.setEnabled(false)
        XCTAssertFalse(store.isEnabled)
    }
}
