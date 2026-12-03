import XCTest
@testable import ScoutCapture

@MainActor
final class ChecklistAreaPreferenceStoreTests: XCTestCase {
    func testFiltersStayScopedToChecklistAndSessionAndAllClearsSelection() throws {
        let suite = "ScoutCapture.ChecklistAreaTest.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = UserDefaultsChecklistAreaPreferenceStore(defaults: defaults)
        let sessionID = UUID()
        let otherSessionID = UUID()

        store.save("north", list: "guided", sessionID: sessionID)
        XCTAssertEqual(store.load(list: "guided", sessionID: sessionID), "north")
        XCTAssertNil(store.load(list: "flagged", sessionID: sessionID))
        XCTAssertNil(store.load(list: "guided", sessionID: otherSessionID))

        store.save(nil, list: "guided", sessionID: sessionID)
        XCTAssertNil(store.load(list: "guided", sessionID: sessionID))
    }
}
