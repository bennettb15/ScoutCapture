import XCTest
@testable import ScoutCapture

final class SnapshotModeReceiptStoreTests: XCTestCase {
    func testExistingReceiptLoadsAndPropertiesStayIsolated() throws {
        let suite = "SnapshotModeReceipt-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let firstProperty = UUID()
        let secondProperty = UUID()
        let firstSnapshot = UUID()
        let secondSnapshot = UUID()
        defaults.set(firstSnapshot.uuidString,
                     forKey: "scout.snapshotSessionModes.v5.\(firstProperty.uuidString)")
        let store = UserDefaultsSnapshotModeReceiptStore(userDefaults: defaults)

        XCTAssertEqual(store.load(propertyID: firstProperty), firstSnapshot)
        XCTAssertNil(store.load(propertyID: secondProperty))
        store.save(snapshotID: secondSnapshot, propertyID: secondProperty)
        XCTAssertEqual(store.load(propertyID: firstProperty), firstSnapshot)
        XCTAssertEqual(store.load(propertyID: secondProperty), secondSnapshot)
        XCTAssertEqual(defaults.string(forKey: "scout.snapshotSessionModes.v5.\(secondProperty.uuidString)"),
                       secondSnapshot.uuidString)
    }
}
