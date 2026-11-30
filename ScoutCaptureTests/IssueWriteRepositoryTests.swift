import XCTest
@testable import ScoutCapture

@MainActor
private final class FakeIssueWriteRepository: IssueWriteRepository {
    private(set) var notes: [IssueNoteWrite] = []
    func syncDetails(_ change: IssueDetailsChange) async throws -> Bool { true }
    func addNote(_ note: IssueNoteWrite) async throws -> Bool {
        notes.append(note)
        return true
    }
}

@MainActor
final class IssueWriteRepositoryTests: XCTestCase {
    func testQueuedNoteUsesInjectedWriterWithStableIdentityOffline() async throws {
        let writer = FakeIssueWriteRepository()
        let suite = "IssueWriteRepositoryTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: FileManager.default.temporaryDirectory
                .appendingPathComponent(suite)),
            userDefaults: defaults, environment: [:],
            issueWriteRepository: writer, disableCloudBackupForTests: true
        )
        defer { app.shutdown() }
        let note = IssueNoteWrite(
            id: UUID(), organizationID: UUID(), propertyID: UUID(),
            issueID: UUID(), note: "Check flashing", createdBy: UUID(), createdAt: Date()
        )
        let saved = try await app._debugWriteIssueNoteForTests(note)
        XCTAssertTrue(saved)
        XCTAssertEqual(writer.notes, [note])
    }
}
