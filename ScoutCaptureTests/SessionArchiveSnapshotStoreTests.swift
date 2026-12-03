import XCTest
@testable import ScoutCapture

private final class RecordingSessionArchiveSnapshotStore: SessionArchiveSnapshotStoring {
    private(set) var deleted: (propertyID: UUID, sessionID: UUID, snapshotName: String)?

    func archiveExists(atPath archivePath: String) -> Bool {
        false
    }

    func createSessionArchiveSnapshot(session: Session, trigger: String, deviceID: String?) throws -> URL? {
        nil
    }

    func deleteSessionArchiveSnapshot(propertyID: UUID, sessionID: UUID, snapshotName: String) throws {
        deleted = (propertyID, sessionID, snapshotName)
    }

    func restoreSessionArchiveSnapshot(propertyID: UUID, sessionID: UUID, snapshotName: String) throws -> Session {
        throw NSError(domain: "SessionArchiveSnapshotStoreTests", code: 1)
    }

    func removeSessionArchiveSnapshot(atPath archivePath: String) -> Bool {
        false
    }
}

@MainActor
final class SessionArchiveSnapshotStoreTests: XCTestCase {
    func testAppStateUsesInjectedArchiveStoreForDeletion() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ScoutCapture-ArchiveStore-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let defaultsName = "ScoutCapture-ArchiveStore-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: defaultsName))
        defer { defaults.removePersistentDomain(forName: defaultsName) }
        let store = RecordingSessionArchiveSnapshotStore()
        let appState = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            userDefaults: defaults,
            sessionArchiveSnapshotStore: store,
            disableCloudBackupForTests: true
        )
        let propertyID = UUID()
        let sessionID = UUID()

        XCTAssertTrue(appState.deleteSessionArchiveSnapshot(
            propertyID: propertyID,
            sessionID: sessionID,
            snapshotName: "test-snapshot"
        ))
        XCTAssertEqual(store.deleted?.propertyID, propertyID)
        XCTAssertEqual(store.deleted?.sessionID, sessionID)
        XCTAssertEqual(store.deleted?.snapshotName, "test-snapshot")
    }
}
