import XCTest
@testable import ScoutCapture

private final class RecordingSessionFileLocator: SessionFileLocating {
    let store: LocalStore
    let folderURL: URL
    private(set) var requestedSessionIDs: [UUID] = []

    init(store: LocalStore, folderURL: URL) {
        self.store = store
        self.folderURL = folderURL
    }

    func sessionFolderURL(propertyID: UUID, sessionID: UUID) -> URL {
        requestedSessionIDs.append(sessionID)
        return folderURL
    }

    func sessionJSONURL(propertyID: UUID, sessionID: UUID) -> URL {
        store.sessionJSONURL(propertyID: propertyID, sessionID: sessionID)
    }

    func originalsFolderURL(propertyID: UUID, sessionID: UUID) -> URL {
        store.originalsFolderURL(propertyID: propertyID, sessionID: sessionID)
    }

    func resolveSessionRelativeFileURL(propertyID: UUID, sessionID: UUID, relativePath: String) -> URL? {
        store.resolveSessionRelativeFileURL(
            propertyID: propertyID, sessionID: sessionID, relativePath: relativePath
        )
    }
}

final class SessionFileLocatorTests: XCTestCase {
    func testSessionPathsResolveAnExistingOriginalAndRejectMissingMedia() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("SessionFileLocator-(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let locator = LocalSessionFileLocator(store: LocalStore(testStorageRootURL: root))
        let propertyID = UUID(), sessionID = UUID()
        let sessionURL = locator.sessionFolderURL(propertyID: propertyID, sessionID: sessionID)
        XCTAssertEqual(locator.sessionJSONURL(propertyID: propertyID, sessionID: sessionID),
                       sessionURL.appendingPathComponent("session.json"))
        let originalsURL = locator.originalsFolderURL(propertyID: propertyID, sessionID: sessionID)
        let originalURL = originalsURL.appendingPathComponent("photo.jpg")
        try FileManager.default.createDirectory(at: originalsURL, withIntermediateDirectories: true)
        try Data("photo".utf8).write(to: originalURL)
        XCTAssertEqual(locator.resolveSessionRelativeFileURL(
            propertyID: propertyID, sessionID: sessionID, relativePath: "Originals/photo.jpg"
        ), originalURL)
        XCTAssertNil(locator.resolveSessionRelativeFileURL(
            propertyID: propertyID, sessionID: sessionID, relativePath: "Originals/missing.jpg"
        ))
    }

    @MainActor
    func testRecoveredMediaDiagnosticsUsesInjectedSessionFolder() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("SessionFileLocatorInjection-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "SessionFileLocatorInjection-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = LocalStore(testStorageRootURL: root)
        let customFolder = root.appendingPathComponent("AlternateSession", isDirectory: true)
        let locator = RecordingSessionFileLocator(store: store, folderURL: customFolder)
        let app = AppState(
            localStore: store, userDefaults: defaults,
            sessionFileLocator: locator, disableCloudBackupForTests: true
        )
        defer { app.shutdown() }
        let propertyID = UUID(), sessionID = UUID(), snapshotID = UUID()
        let recovered = app.sessionSnapshotRecoveredMediaDirectoryURLForDiagnostics(
            propertyID: propertyID, sessionID: sessionID, snapshotID: snapshotID
        )
        XCTAssertEqual(locator.requestedSessionIDs, [sessionID])
        XCTAssertEqual(recovered, customFolder
            .appendingPathComponent("RecoveredMedia/SnapshotMedia/\(snapshotID.uuidString.lowercased())", isDirectory: true))
    }
}
