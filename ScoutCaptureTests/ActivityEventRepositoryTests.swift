import XCTest
@testable import ScoutCapture

private final class EmptyActivityTestBundle: Bundle {
    override func object(forInfoDictionaryKey key: String) -> Any? { nil }
}

@MainActor
private final class FakeActivityEventRepository: ActivityEventRepository {
    var events: [ActivityEventRecord] = []
    var organizationCalls: [(UUID, Int)] = []
    var inserted: [ActivityEventWrite] = []

    func organizationEvents(organizationID: UUID, limit: Int) async throws -> [ActivityEventRecord] {
        organizationCalls.append((organizationID, limit))
        return events
    }
    func propertyEvents(organizationID: UUID, propertyID: UUID, limit: Int) async throws -> [ActivityEventRecord] { [] }
    func sessionEvents(organizationID: UUID, sessionIDs: [UUID], limit: Int) async throws -> [ActivityEventRecord] { [] }
    func insert(_ event: ActivityEventWrite) async throws { inserted.append(event) }
}

@MainActor
final class ActivityEventRepositoryTests: XCTestCase {
    func testPropertyActivityRequiresSessionReaderInsteadOfCrashing() async throws {
        let suite = "ActivityPropertyDependencyTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: FileManager.default.temporaryDirectory
                .appendingPathComponent(suite)),
            userDefaults: defaults, environment: [:],
            bundle: EmptyActivityTestBundle(),
            activityEventRepository: FakeActivityEventRepository(),
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }
        do {
            _ = try await app.fetchActivityFeed(orgID: UUID(), propertyID: UUID())
            XCTFail("Property activity should require a session reader")
        } catch let error as ActivityFeedReadError {
            XCTAssertEqual(error, .missingSessionReader)
        }
    }

    func testInjectedRepositoryReadsAndWritesActivityWithoutSupabase() async throws {
        let repository = FakeActivityEventRepository()
        let orgID = UUID()
        repository.events = [ActivityEventRecord(
            id: UUID(), organizationID: orgID, sessionID: nil, propertyID: nil,
            actorUserID: nil, eventType: "member.invited",
            payloadJSON: Data("{\"member_email\":\"test@example.com\"}".utf8),
            createdAt: Date(timeIntervalSince1970: 1_764_500_000)
        )]
        let suite = "ActivityEventRepositoryTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root), userDefaults: defaults,
            environment: [:], activityEventRepository: repository,
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        let feed = try await app.fetchActivityFeed(orgID: orgID, limit: 7)
        XCTAssertEqual(feed.map(\.eventType), ["member.invited"])
        XCTAssertEqual(repository.organizationCalls.count, 1)
        XCTAssertEqual(repository.organizationCalls.first?.0, orgID)
        XCTAssertEqual(repository.organizationCalls.first?.1, 7)

        await app.emitAuditEvent(
            orgID: orgID, eventType: "test.event",
            payload: ["client_event_id": UUID().uuidString, "detail": "saved"]
        )
        XCTAssertEqual(repository.inserted.count, 1)
        XCTAssertEqual(repository.inserted.first?.organizationID, orgID)
        XCTAssertEqual(repository.inserted.first?.eventType, "test.event")
        let payload = try XCTUnwrap(repository.inserted.first?.payloadJSON)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: payload) as? [String: Any])
        XCTAssertEqual(object["detail"] as? String, "saved")
    }
}
