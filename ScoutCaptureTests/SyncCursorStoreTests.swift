import XCTest
@testable import ScoutCapture

private final class FakeSyncCursorStore: SyncCursorStoring {
    var cursors: [String: Date] = [:]
    private(set) var clearedOrganizationIDs: [UUID] = []

    private func key(_ entity: String, _ orgID: UUID) -> String {
        "\(entity)|\(orgID.uuidString)"
    }

    func read(entity: String, orgID: UUID) -> Date? { cursors[key(entity, orgID)] }
    func write(entity: String, orgID: UUID, date: Date) { cursors[key(entity, orgID)] = date }
    func clear(orgID: UUID) {
        clearedOrganizationIDs.append(orgID)
        cursors.removeValue(forKey: key("properties", orgID))
        cursors.removeValue(forKey: key("sessions", orgID))
    }
}

@MainActor
final class SyncCursorStoreTests: XCTestCase {
    func testUserDefaultsAdapterKeepsOrgScopedKeysAndDateFormat() throws {
        let suite = "SyncCursorStore-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = UserDefaultsSyncCursorStore(userDefaults: defaults)
        let firstOrg = UUID()
        let secondOrg = UUID()
        let firstDate = Date(timeIntervalSinceReferenceDate: 123.5)
        let secondDate = Date(timeIntervalSinceReferenceDate: 456.25)
        XCTAssertNil(store.read(entity: "properties", orgID: firstOrg))
        store.write(entity: "properties", orgID: firstOrg, date: firstDate)
        store.write(entity: "sessions", orgID: secondOrg, date: secondDate)
        XCTAssertEqual(defaults.double(forKey: "scoutcapture.syncCursor.properties.\(firstOrg.uuidString.lowercased())"), 123.5)
        XCTAssertEqual(store.read(entity: "properties", orgID: firstOrg), firstDate)
        store.clear(orgID: firstOrg)
        XCTAssertNil(store.read(entity: "properties", orgID: firstOrg))
        XCTAssertEqual(store.read(entity: "sessions", orgID: secondOrg), secondDate)
    }

    func testAppStateUsesInjectedStoreAndNeverRegresses() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("SyncCursorInjection-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "SyncCursorInjection-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let fake = FakeSyncCursorStore()
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root), userDefaults: defaults,
            syncCursorStore: fake, environment: [:], disableCloudBackupForTests: true
        )
        defer { app.shutdown() }
        let orgID = UUID()
        let newer = Date(timeIntervalSinceReferenceDate: 300)
        let older = Date(timeIntervalSinceReferenceDate: 100)
        app._debugWriteSyncCursorForTests(entity: "properties", orgID: orgID, date: newer)
        app._debugAdvanceSyncCursorForTests(entity: "properties", orgID: orgID, updatedAts: [older])
        XCTAssertEqual(app._debugReadSyncCursorForTests(entity: "properties", orgID: orgID), newer)
        app._debugClearSyncCursorsForTests(orgID: orgID)
        XCTAssertNil(app._debugReadSyncCursorForTests(entity: "properties", orgID: orgID))
        XCTAssertEqual(fake.clearedOrganizationIDs, [orgID])
    }
}
