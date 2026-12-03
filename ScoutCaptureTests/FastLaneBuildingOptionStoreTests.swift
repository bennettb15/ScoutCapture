import XCTest
@testable import ScoutCapture

@MainActor
final class FastLaneBuildingOptionStoreTests: XCTestCase {
    func testBuildingListUsesExistingPreferenceKeyAndRejectsInvalidData() throws {
        let suite = "ScoutCapture.BuildingOptionTest.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = UserDefaultsFastLaneBuildingOptionStore(defaults: defaults)
        let key = "scout.capture.building.options.v1"

        XCTAssertNil(store.load())
        store.save(["B1", "Add"])
        XCTAssertEqual(store.load(), ["B1", "Add"])
        XCTAssertEqual(try JSONDecoder().decode([String].self, from: XCTUnwrap(defaults.data(forKey: key))), ["B1", "Add"])
        defaults.set(Data("invalid".utf8), forKey: key)
        XCTAssertNil(store.load())
    }
}
