import XCTest
@testable import ScoutCapture

final class PropertyActivationTrackerTests: XCTestCase {
    func testLegacyActivationMapProtectsRecentPropertyAndPrunesOldEntry() throws {
        let suite = "PropertyActivationTracker-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let staleID = UUID()
        let recentID = UUID()
        let activeID = UUID()
        let key = "scoutcapture.propertyActivationTimestamps.v1"
        defaults.set([staleID.uuidString: 700.0, recentID.uuidString: 950.0], forKey: key)
        let tracker = UserDefaultsPropertyActivationTracker(userDefaults: defaults)
        let now = Date(timeIntervalSince1970: 1_000)

        XCTAssertTrue(tracker.isRecentlyActive(propertyID: recentID, now: now, within: 100))
        XCTAssertFalse(tracker.isRecentlyActive(propertyID: staleID, now: now, within: 100))
        tracker.markActive(propertyID: activeID, at: now, retentionWindow: 100)
        let saved = try XCTUnwrap(defaults.dictionary(forKey: key))
        XCTAssertNil(saved[staleID.uuidString])
        XCTAssertEqual(saved[recentID.uuidString] as? Double, 950)
        XCTAssertEqual(saved[activeID.uuidString] as? Double, 1_000)
        XCTAssertFalse(tracker.isRecentlyActive(
            propertyID: recentID, now: Date(timeIntervalSince1970: 1_050), within: 100
        ))
        XCTAssertTrue(tracker.isRecentlyActive(propertyID: activeID, now: now, within: 100))
        tracker.clear()
        XCTAssertNil(defaults.object(forKey: key))
    }
}
