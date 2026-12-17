import XCTest
@testable import ScoutCapture

@MainActor
private final class FakeSessionUploadIntentRepository: SessionUploadIntentRepository {
    private(set) var registered: [SessionUploadIntent] = []
    private(set) var lookedUpSessionIDs: [UUID] = []
    var completedID: UUID?

    func register(_ intent: SessionUploadIntent) async throws { registered.append(intent) }
    func completedSnapshotID(sessionID: UUID) async throws -> UUID? {
        lookedUpSessionIDs.append(sessionID)
        return completedID
    }
}

@MainActor
final class SessionUploadIntentRepositoryTests: XCTestCase {
    func testInjectedRepositoryHandlesRegistrationAndCompletionWithoutSupabase() async throws {
        let repository = FakeSessionUploadIntentRepository()
        let suite = "SessionUploadIntentRepositoryTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: FileManager.default.temporaryDirectory
                .appendingPathComponent(suite)),
            userDefaults: defaults, environment: [:],
            sessionUploadIntentRepository: repository, disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        let intent = SessionUploadIntent(
            organizationID: UUID(), propertyID: UUID(), sessionID: UUID(),
            sessionType: .fullDocumentation, reportMode: "all", expectedShotCount: 3,
            currentShotIDs: [UUID(), UUID(), UUID()]
        )
        try await app._debugSessionUploadIntentForTests(intent)
        XCTAssertEqual(repository.registered.count, 1)
        XCTAssertEqual(repository.registered.first?.sessionID, intent.sessionID)
        XCTAssertEqual(repository.registered.first?.expectedShotCount, 3)
        XCTAssertEqual(repository.registered.first?.currentShotIDs, intent.currentShotIDs)

        let completedID = UUID()
        repository.completedID = completedID
        let result = await app._debugCompletedBackgroundUploadSnapshotIDForTests(sessionID: intent.sessionID)
        XCTAssertEqual(result, completedID)
        XCTAssertEqual(repository.lookedUpSessionIDs, [intent.sessionID])
    }
}
