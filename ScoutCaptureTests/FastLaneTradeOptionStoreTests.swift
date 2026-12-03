import XCTest
@testable import ScoutCapture

@MainActor
final class FastLaneTradeOptionStoreTests: XCTestCase {
    func testTradeListUsesExistingPreferenceKeyAndRejectsInvalidData() throws {
        let suite = "ScoutCapture.TradeOptionTest.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = UserDefaultsFastLaneTradeOptionStore(defaults: defaults)
        let key = "scout.capture.trade.options.v1"

        XCTAssertNil(store.load())
        store.save(["Masonry", "Roofing"])
        XCTAssertEqual(store.load(), ["Masonry", "Roofing"])
        XCTAssertEqual(try JSONDecoder().decode([String].self, from: XCTUnwrap(defaults.data(forKey: key))), ["Masonry", "Roofing"])
        defaults.set(Data("invalid".utf8), forKey: key)
        XCTAssertNil(store.load())
    }
}
