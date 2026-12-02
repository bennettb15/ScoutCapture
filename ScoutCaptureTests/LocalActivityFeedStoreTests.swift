import XCTest
@testable import ScoutCapture

private final class FakeLocalActivityFeedStore: LocalActivityFeedStoring {
    var data: Data?
    private(set) var saveCount = 0

    func load() -> Data? { data }
    func save(_ data: Data) {
        self.data = data
        saveCount += 1
    }
}

@MainActor
private final class EmptyActivityFeedRepository: ActivityEventRepository {
    func organizationEvents(organizationID: UUID, limit: Int) async throws -> [ActivityEventRecord] { [] }
    func propertyEvents(organizationID: UUID, propertyID: UUID, limit: Int) async throws -> [ActivityEventRecord] { [] }
    func sessionEvents(organizationID: UUID, sessionIDs: [UUID], limit: Int) async throws -> [ActivityEventRecord] { [] }
    func insert(_ event: ActivityEventWrite) async throws {}
}

@MainActor
final class LocalActivityFeedStoreTests: XCTestCase {
    func testUserDefaultsAdapterKeepsExistingKeyAndBytes() throws {
        let suite = "LocalActivityFeed-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = UserDefaultsLocalActivityFeedStore(userDefaults: defaults)
        XCTAssertNil(store.load())
        let payload = Data("[{\"eventType\":\"draft.saved\"}]".utf8)
        store.save(payload)
        XCTAssertEqual(defaults.data(forKey: "scoutcapture.localActivityFeed.v1"), payload)
        XCTAssertEqual(store.load(), payload)
    }

    func testInjectedStoreCarriesAuditEventIntoActivityFeed() async throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("ActivityFeedStore-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "LocalActivityFeed-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = FakeLocalActivityFeedStore()
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            userDefaults: defaults,
            localActivityFeedStore: store,
            environment: [:],
            activityEventRepository: EmptyActivityFeedRepository(),
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }
        let orgID = UUID()
        await app.emitAuditEvent(orgID: orgID, eventType: "draft.saved", payload: ["detail": "offline"])
        XCTAssertEqual(store.saveCount, 1)
        XCTAssertNotNil(store.data)
        let feed = try await app.fetchActivityFeed(orgID: orgID)
        XCTAssertEqual(feed.map(\.eventType), ["draft.saved"])
    }
}
