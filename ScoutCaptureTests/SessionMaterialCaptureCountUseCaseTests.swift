import XCTest
@testable import ScoutCapture

private struct MaterialCaptureMetadataReader: SessionMetadataReading {
    let metadata: SessionMetadata?

    func loadSessionMetadata(
        propertyID: UUID, sessionID: UUID, observations: [Observation]?
    ) throws -> SessionMetadata {
        guard let metadata else { throw NSError(domain: "Test", code: 1) }
        return metadata
    }

    func fetchSessionMetadataIDs(propertyID: UUID) throws -> [UUID] { [] }
}

private struct MaterialCaptureFileLocator: SessionFileLocating {
    let availablePaths: Set<String>
    private let root = URL(fileURLWithPath: "/test")

    func sessionsFolderURL(propertyID: UUID) -> URL { root }
    func sessionFolderURL(propertyID: UUID, sessionID: UUID) -> URL { root }
    func sessionJSONURL(propertyID: UUID, sessionID: UUID) -> URL { root }
    func originalsFolderURL(propertyID: UUID, sessionID: UUID) -> URL { root }
    func resolveSessionRelativeFileURL(
        propertyID: UUID, sessionID: UUID, relativePath: String
    ) -> URL? {
        availablePaths.contains(relativePath) ? root.appendingPathComponent(relativePath) : nil
    }
}

@MainActor
final class SessionMaterialCaptureCountUseCaseTests: XCTestCase {
    func testStatusSnapshotReadsSavedMetadataWithoutRebuildingHubIndex() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ScoutCapture-StatusSnapshot-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = LocalStore(testStorageRootURL: root)
        let session = Session(propertyID: UUID())
        let metadata = SessionMetadata(
            schemaVersion: 12, propertyID: session.propertyID, sessionID: session.id,
            propertyNameAtCapture: "Test", propertyNameAtExport: nil,
            startedAt: session.startedAt, endedAt: nil,
            status: .draft, isBaselineSession: false, exportedAt: nil,
            appVersion: "2.0", deviceModel: "Test", osVersion: "Test",
            shots: [], issues: []
        )
        let folder = store.sessionFolderURL(propertyID: session.propertyID, sessionID: session.id)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(metadata).write(to: store.sessionJSONURL(
            propertyID: session.propertyID, sessionID: session.id
        ))
        let hubIndex = root.appendingPathComponent("SCOUT/hub-index.json")
        try? FileManager.default.removeItem(at: hubIndex)

        let snapshot = try store.loadSessionMetadataSnapshot(
            propertyID: session.propertyID, sessionID: session.id
        )

        XCTAssertEqual(snapshot.sessionID, session.id)
        XCTAssertEqual(snapshot.status, .draft)
        XCTAssertFalse(FileManager.default.fileExists(atPath: hubIndex.path))
    }

    private func shot(
        session: Session,
        createdAt: TimeInterval = 150,
        captureKind: String? = nil,
        path: String = "Originals/photo.jpg",
        lifecycle: ShotLifecycleState = .active
    ) -> ShotMetadata {
        ShotMetadata(
            shotID: UUID(), propertyID: session.propertyID, sessionID: session.id,
            createdAt: Date(timeIntervalSince1970: createdAt),
            updatedAt: Date(timeIntervalSince1970: createdAt),
            building: "B1", elevation: "North", detailType: "Overview",
            angleIndex: 1, shotKey: "b1|north|overview|1",
            isGuided: false, isFlagged: false, issueID: nil, issueStatus: nil,
            captureKind: captureKind, noteText: nil, noteCategory: nil,
            originalFilename: "photo.jpg", originalRelativePath: path,
            originalByteSize: 10, stampedFilename: nil, stampedRelativePath: nil,
            captureMode: nil, lens: nil, exifOrientation: nil,
            latitude: nil, longitude: nil, accuracyMeters: nil,
            imageWidth: nil, imageHeight: nil, lifecycleState: lifecycle
        )
    }

    func testCountsOnlyCurrentActivePhotosWithAvailableOriginals() {
        let session = Session(
            propertyID: UUID(), startedAt: Date(timeIntervalSince1970: 100),
            endedAt: Date(timeIntervalSince1970: 200)
        )
        let shots = [
            shot(session: session),
            shot(session: session, createdAt: 100),
            shot(session: session, createdAt: 99),
            shot(session: session, createdAt: 201),
            shot(session: session, captureKind: " ReClAsSiFiEd "),
            shot(session: session, captureKind: "reference"),
            shot(session: session, captureKind: "restored"),
            shot(session: session, captureKind: "historical"),
            shot(session: session, lifecycle: .retired),
            shot(session: session, path: "Originals/missing.jpg"),
            shot(session: session, path: "  ")
        ]
        let metadata = SessionMetadata(
            schemaVersion: 12, propertyID: session.propertyID, sessionID: session.id,
            propertyNameAtCapture: "Test", propertyNameAtExport: nil,
            startedAt: session.startedAt, endedAt: session.endedAt,
            status: .draft, isBaselineSession: false, exportedAt: nil,
            appVersion: "2.0", deviceModel: "Test", osVersion: "Test",
            shots: shots, issues: []
        )
        let useCase = SessionMaterialCaptureCountUseCase(
            metadataReader: MaterialCaptureMetadataReader(metadata: metadata),
            fileLocator: MaterialCaptureFileLocator(availablePaths: ["Originals/photo.jpg"])
        )
        XCTAssertEqual(useCase.count(for: session), 2)
    }

    func testUnavailableMetadataCountsAsZero() {
        let session = Session(propertyID: UUID())
        let useCase = SessionMaterialCaptureCountUseCase(
            metadataReader: MaterialCaptureMetadataReader(metadata: nil),
            fileLocator: MaterialCaptureFileLocator(availablePaths: [])
        )
        XCTAssertEqual(useCase.count(for: session), 0)
    }
}
