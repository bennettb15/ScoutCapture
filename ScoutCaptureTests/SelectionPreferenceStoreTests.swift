import XCTest
@testable import ScoutCapture

private final class FakeSelectionPreferenceStore: SelectionPreferenceStoring {
    var selected: UUID?
    var organizations: [String: UUID] = [:]
    private(set) var selectedSaves: [UUID?] = []

    init(selected: UUID? = nil) { self.selected = selected }

    func selectedPropertyID() -> UUID? { selected }

    func saveSelectedPropertyID(_ id: UUID?) {
        selected = id
        selectedSaves.append(id)
    }

    func activeOrganizationID(for userID: UUID?) -> UUID? {
        organizations[userID?.uuidString.lowercased() ?? "anonymous"]
    }

    func saveActiveOrganizationID(_ id: UUID?, for userID: UUID?) {
        let key = userID?.uuidString.lowercased() ?? "anonymous"
        organizations[key] = id
    }
}

@MainActor
final class SelectionPreferenceStoreTests: XCTestCase {
    func testUserDefaultsAdapterKeepsExistingKeysAndPerUserScope() throws {
        let suite = "SelectionPreferences-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = UserDefaultsSelectionPreferenceStore(userDefaults: defaults)
        let propertyID = UUID()
        let userID = UUID()
        let orgID = UUID()
        let anonymousOrgID = UUID()

        store.saveSelectedPropertyID(propertyID)
        store.saveActiveOrganizationID(orgID, for: userID)
        store.saveActiveOrganizationID(anonymousOrgID, for: nil)
        XCTAssertEqual(defaults.string(forKey: "scoutcapture.selectedPropertyID"), propertyID.uuidString)
        XCTAssertEqual(defaults.string(forKey: "scoutcapture.activeOrganizationID.\(userID.uuidString.lowercased())"), orgID.uuidString)
        XCTAssertEqual(defaults.string(forKey: "scoutcapture.activeOrganizationID"), anonymousOrgID.uuidString)
        XCTAssertEqual(store.selectedPropertyID(), propertyID)
        XCTAssertEqual(store.activeOrganizationID(for: userID), orgID)
        XCTAssertEqual(store.activeOrganizationID(for: nil), anonymousOrgID)

        store.saveSelectedPropertyID(nil)
        store.saveActiveOrganizationID(nil, for: userID)
        XCTAssertNil(store.selectedPropertyID())
        XCTAssertNil(store.activeOrganizationID(for: userID))
        XCTAssertEqual(store.activeOrganizationID(for: nil), anonymousOrgID)
    }

    func testMalformedSavedIDsAreIgnored() throws {
        let suite = "SelectionPreferences-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("invalid", forKey: "scoutcapture.selectedPropertyID")
        defaults.set("invalid", forKey: "scoutcapture.activeOrganizationID")
        let store = UserDefaultsSelectionPreferenceStore(userDefaults: defaults)
        XCTAssertNil(store.selectedPropertyID())
        XCTAssertNil(store.activeOrganizationID(for: nil))
    }

    func testAppStateUsesInjectedSelectionStore() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("SelectionStore-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "SelectionStore-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let initiallySelected = UUID()
        let fake = FakeSelectionPreferenceStore(selected: initiallySelected)
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            userDefaults: defaults,
            selectionPreferenceStore: fake,
            environment: [:],
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }
        XCTAssertEqual(app.selectedPropertyID, initiallySelected)
        let nextPropertyID = UUID()
        app.selectedPropertyID = nextPropertyID
        XCTAssertEqual(fake.selected, nextPropertyID)
        XCTAssertEqual(fake.selectedSaves.last!, nextPropertyID)

        let orgID = UUID()
        app._debugSetOrganizationContextForTests(
            memberships: [ActiveOrganizationMembership(id: orgID, name: "Selection Test", role: "owner")],
            activeOrganizationID: orgID, ready: true
        )
        XCTAssertEqual(fake.activeOrganizationID(for: nil), orgID)
    }
}
