import XCTest
import UIKit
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

private final class RecordingReportFileDeleter: ReportLibraryFileDeleting {
    private(set) var deletedIdentifiers: [String] = []

    func deleteFiles(localIdentifiers: [String]) -> Bool {
        deletedIdentifiers = localIdentifiers
        return true
    }
}

private final class RecordingReportMediaFiles: ReportLibraryMediaFileReading {
    private(set) var listedFolders: [URL] = []

    func firstExistingURL(in candidates: [URL]) -> URL? { nil }

    func originalFiles(in folder: URL) -> [ReportLibraryMediaFile] {
        listedFolders.append(folder)
        return []
    }
}

@MainActor
final class ReportLibraryReadSourcesTests: XCTestCase {
    func testReportLibrarySavesEncodedOriginalThroughInjectedWriter() async throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("ReportOriginalWrite-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = LocalStore(testStorageRootURL: root)
        let organization = try store.createOrganization(Organization(name: "Photo Writer Org"))
        let property = try store.createProperty(Property(orgId: organization.id, name: "Photo Writer Test"))
        let session = try store.upsertSession(Session(propertyID: property.id))
        let app = AppState(localStore: store, disableCloudBackupForTests: true)
        defer { app.shutdown() }
        let model = ReportLibraryModel()
        model.setOriginalPhotoFileWriter(app.makeReportOriginalPhotoFileWriter())
        let image = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { renderer in
            UIColor.blue.setFill()
            renderer.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }
        let sourceData = try XCTUnwrap(image.jpegData(compressionQuality: 0.8))
        let shotID = UUID()
        let saved = expectation(description: "Original photo saved")
        var savedPath: String?
        model.savePhotoDataToSession(
            data: sourceData, propertyID: property.id, sessionID: session.id,
            shotID: shotID, captureDate: Date()
        ) { success, path, error in
            XCTAssertTrue(success, error ?? "Photo save failed")
            savedPath = path
            saved.fulfill()
        }
        await fulfillment(of: [saved], timeout: 10)

        let path = try XCTUnwrap(savedPath)
        XCTAssertEqual(URL(fileURLWithPath: path).lastPathComponent, "\(shotID.uuidString).jpg")
        XCTAssertNotNil(UIImage(data: try Data(contentsOf: URL(fileURLWithPath: path))))
    }

    func testReportLibraryDeletionUsesInjectedStore() async throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("ReportLibraryDelete-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let original = root.appendingPathComponent("original.jpg")
        try Data([1, 2, 3]).write(to: original)
        let store = LocalStore(testStorageRootURL: root)
        XCTAssertTrue(LocalReportLibraryFileDeleter(store: store)
            .deleteFiles(localIdentifiers: [original.path]))
        XCTAssertFalse(FileManager.default.fileExists(atPath: original.path))

        let injected = RecordingReportFileDeleter()
        let app = AppState(
            localStore: store, reportLibraryFileDeleter: injected,
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }
        let model = ReportLibraryModel()
        model.setFileDeleter(app.makeReportLibraryFileDeleter())
        let completed = expectation(description: "Gallery deletion completes")
        model.deleteAssetsFromAlbum(localIdentifiers: [original.path]) { success in
            XCTAssertTrue(success)
            completed.fulfill()
        }
        await fulfillment(of: [completed], timeout: 5)
        XCTAssertEqual(injected.deletedIdentifiers, [original.path])
    }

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

    func testLegacyGalleryFolderUsesInjectedMediaReader() {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ReportLibraryMedia-\(UUID().uuidString)", isDirectory: true)
        let sessions = RecordingReportSessions()
        let metadata = RecordingReportMetadata()
        let files = RecordingReportFiles(root: root)
        let mediaFiles = RecordingReportMediaFiles()
        let model = ReportLibraryModel()
        model.setReadSources(ReportLibraryReadSources(
            sessions: sessions, metadata: metadata, files: files, mediaFiles: mediaFiles
        ))

        model.setSessionContext(propertyID: UUID(), sessionID: UUID())

        XCTAssertEqual(mediaFiles.listedFolders, [root.appendingPathComponent("Originals", isDirectory: true)])
    }
}
