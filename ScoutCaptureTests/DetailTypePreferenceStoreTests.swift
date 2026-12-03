import XCTest
@testable import ScoutCapture

private final class RecordingDetailTypePreferenceStore: DetailTypePreferenceStoring {
    var items: [String: [DetailTypesModel.DetailTypeItem]] = [:]
    var selections: [String: String] = [:]
    var migrations: Set<String> = []

    func loadItems(key: String, legacyKeys: [String]) -> [DetailTypesModel.DetailTypeItem] {
        items[key] ?? []
    }

    func saveItems(_ values: [DetailTypesModel.DetailTypeItem], key: String) {
        items[key] = values
    }

    func selectedValue(key: String, legacyKeys: [String]) -> String {
        selections[key] ?? ""
    }

    func saveSelectedValue(_ value: String, key: String) {
        selections[key] = value
    }

    func hasCompletedMigration(key: String) -> Bool { migrations.contains(key) }
    func markMigrationComplete(key: String) { migrations.insert(key) }
}

@MainActor
final class DetailTypePreferenceStoreTests: XCTestCase {
    func testDefaultAdapterReadsLegacyStringListAndSelection() throws {
        let suite = "DetailTypePreferences-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let legacyListKey = "scout.detailTypes.interior.list.v2"
        let currentListKey = "scout.detailTypes.residential.interior.list.v1"
        let legacySelectionKey = "scout.detailTypes.interior.selected.v2"
        let currentSelectionKey = "scout.detailTypes.residential.interior.selected.v1"
        defaults.set(try JSONEncoder().encode(["Overview", "Kitchen"]), forKey: legacyListKey)
        defaults.set("Kitchen", forKey: legacySelectionKey)
        let store = UserDefaultsDetailTypePreferenceStore(userDefaults: defaults)

        XCTAssertEqual(store.loadItems(key: currentListKey, legacyKeys: [legacyListKey]).map(\.name), ["Overview", "Kitchen"])
        XCTAssertEqual(store.selectedValue(key: currentSelectionKey, legacyKeys: [legacySelectionKey]), "Kitchen")
        store.saveItems([DetailTypesModel.DetailTypeItem(name: "Entry")], key: currentListKey)
        store.saveSelectedValue("Entry", key: currentSelectionKey)
        XCTAssertEqual(store.loadItems(key: currentListKey, legacyKeys: [legacyListKey]).map(\.name), ["Entry"])
        XCTAssertEqual(defaults.string(forKey: currentSelectionKey), "Entry")
    }

    func testModelUsesInjectedStoreForSelectionAndMigration() {
        let store = RecordingDetailTypePreferenceStore()
        let listKey = "scout.detailTypes.residential.interior.list.v1"
        let selectionKey = "scout.detailTypes.residential.interior.selected.v1"
        store.items[listKey] = [
            DetailTypesModel.DetailTypeItem(name: "Overview"),
            DetailTypesModel.DetailTypeItem(name: "Kitchen")
        ]
        store.selections[selectionKey] = "Kitchen"
        let model = DetailTypesModel(preferences: store)

        XCTAssertEqual(model.selected(for: .interior, profile: .residential), "Kitchen")
        model.setSelected("Overview", for: .interior, profile: .residential)
        XCTAssertEqual(store.selections[selectionKey], "Overview")
        XCTAssertEqual(store.items[listKey]?.first?.name, "Overview")
        XCTAssertTrue(store.migrations.contains("scout.detailTypes.residential.interior.additions.2026-10-09"))
        XCTAssertTrue(store.migrations.contains("scout.detailTypes.residential.interior.additions.order.2026-10-09"))
    }
}
