import XCTest
@testable import ScoutCapture

private struct StubPendingExportDataPreparer: PendingExportDataPreparing {
    func validatedSessionExportArtifacts(for session: Session) throws -> PreparedSessionExportArtifacts {
        XCTFail("Unexpected artifact preparation")
        throw NSError(domain: "StubPendingExportDataPreparer", code: 1)
    }

    func exportPropertyFolderName(propertyID: UUID) throws -> String { "injected-folder" }

    func loadSessionMetadata(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata {
        XCTFail("Unexpected metadata read")
        throw NSError(domain: "StubPendingExportDataPreparer", code: 2)
    }

    func exportCSVFiles(for metadata: SessionMetadata) -> [(filename: String, data: Data)] { [] }
}

@MainActor
final class PendingExportDataPreparerTests: XCTestCase {
    func testAppStateUsesInjectedManualExportSource() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("PendingExportDataPreparer-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "PendingExportDataPreparer-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            userDefaults: defaults,
            pendingExportDataPreparer: StubPendingExportDataPreparer(),
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        XCTAssertEqual(try app.makePendingExportDataPreparer().exportPropertyFolderName(propertyID: UUID()),
                       "injected-folder")
    }

    func testDefaultAdapterKeepsLocalPropertyFolderName() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("PendingExportDefault-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = LocalStore(testStorageRootURL: root)
        let org = try store.createOrganization(Organization(name: "Export Org"))
        let property = try store.createProperty(Property(orgId: org.id, name: "Export Property"))
        let adapter = LocalPendingExportDataPreparer(store: store)

        XCTAssertEqual(try adapter.exportPropertyFolderName(propertyID: property.id),
                       try store.exportPropertyFolderName(propertyID: property.id))
    }
}
