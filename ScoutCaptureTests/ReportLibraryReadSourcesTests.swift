import XCTest
@testable import ScoutCapture

private final class RecordingReportSessions: SessionCatalogReading {
    private(set) var fetchedPropertyIDs: [UUID] = []

    func fetchSessions(propertyID: UUID) throws -> [Session] {
        fetchedPropertyIDs.append(propertyID)
        return []
    }

    func fetchSessionsForCacheBuild(propertyID: UUID) throws -> [Session] { [] }
}

private final class RecordingReportMetadata: SessionMetadataReading {
    private(set) var loadedSessionIDs: [UUID] = []

    func loadSessionMetadata(
        propertyID: UUID, sessionID: UUID, observations: [Observation]?
    ) throws -> SessionMetadata {
        loadedSessionIDs.append(sessionID)
        throw NSError(domain: "ReportLibraryReadSourcesTests", code: 1)
    }

    func fetchSessionMetadataIDs(propertyID: UUID) throws -> [UUID] { [] }
}

private final class RecordingReportFiles: SessionFileLocating {
    let root: URL
    private(set) var sessionFolderRequests: [UUID] = []
    private(set) var originalsFolderRequests: [UUID] = []

    init(root: URL) { self.root = root }

    func sessionsFolderURL(propertyID: UUID) -> URL { root }

    func sessionFolderURL(propertyID: UUID, sessionID: UUID) -> URL {
        sessionFolderRequests.append(sessionID)
        return root.appendingPathComponent(sessionID.uuidString, isDirectory: true)
    }

    func sessionJSONURL(propertyID: UUID, sessionID: UUID) -> URL { root }

    func originalsFolderURL(propertyID: UUID, sessionID: UUID) -> URL {
        originalsFolderRequests.append(sessionID)
        return root.appendingPathComponent("Originals", isDirectory: true)
    }

    func resolveSessionRelativeFileURL(
        propertyID: UUID, sessionID: UUID, relativePath: String
    ) -> URL? { nil }
}

@MainActor
final class ReportLibraryReadSourcesTests: XCTestCase {
    func testReportLibraryLoadsThroughInjectedSources() {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("ReportLibraryReads-\(UUID().uuidString)", isDirectory: true)
        let sessions = RecordingReportSessions()
        let metadata = RecordingReportMetadata()
        let files = RecordingReportFiles(root: root)
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            sessionCatalogReader: sessions,
            sessionMetadataReader: metadata,
            sessionFileLocator: files,
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }
        let model = ReportLibraryModel()
        model.setReadSources(app.makeReportLibraryReadSources())
        let propertyID = UUID()
        let sessionID = UUID()

        model.setSessionContext(propertyID: propertyID, sessionID: sessionID)

        XCTAssertEqual(sessions.fetchedPropertyIDs, [propertyID])
        XCTAssertEqual(metadata.loadedSessionIDs, [sessionID])
        XCTAssertEqual(files.sessionFolderRequests, [sessionID])
        XCTAssertEqual(files.originalsFolderRequests, [sessionID])
    }
}
