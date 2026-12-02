import XCTest
@testable import ScoutCapture

@MainActor
final class FastLaneHistoricalReferenceResolverTests: XCTestCase {
    private func fixture() throws -> (URL, LocalStore, UUID, Session, Session) {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("HistoricalReferenceResolver-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let store = LocalStore(testStorageRootURL: root)
        let orgID = UUID()
        _ = try store.createOrganization(Organization(id: orgID, name: "Reference Test"))
        let property = try store.createProperty(Property(
            orgId: orgID, folderId: "reference-test", name: "Reference Test", address: "100 Test Way"
        ))
        let prior = try store.upsertSession(Session(
            propertyID: property.id,
            startedAt: Date(timeIntervalSinceReferenceDate: 10),
            status: .completed
        ))
        let current = try store.upsertSession(Session(
            propertyID: property.id,
            startedAt: Date(timeIntervalSinceReferenceDate: 20),
            status: .draft
        ))
        try store.ensureSessionFileStorage(propertyID: property.id, sessionID: prior.id)
        try store.ensureSessionFileStorage(propertyID: property.id, sessionID: current.id)
        return (root, store, property.id, prior, current)
    }

    private func historicalShot(propertyID: UUID, sessionID: UUID, id: UUID) -> ShotMetadata {
        ShotMetadata(
            shotID: id, propertyID: propertyID, sessionID: sessionID,
            createdAt: Date(timeIntervalSinceReferenceDate: 11),
            updatedAt: Date(timeIntervalSinceReferenceDate: 11),
            building: "B1", elevation: "North", detailType: "Overview", angleIndex: 1,
            shotKey: "b1|north|overview|1", isGuided: true, isFlagged: false,
            issueID: nil, issueStatus: nil, noteText: nil, noteCategory: nil,
            originalFilename: "\(id.uuidString).jpg",
            originalRelativePath: "Originals/\(id.uuidString).jpg",
            originalByteSize: nil, stampedFilename: nil, stampedRelativePath: nil,
            captureMode: nil, lens: nil, exifOrientation: nil,
            latitude: nil, longitude: nil, accuracyMeters: nil,
            imageWidth: nil, imageHeight: nil
        )
    }

    private func addHistoricalPhoto(
        store: LocalStore, propertyID: UUID, session: Session
    ) throws -> String {
        let id = UUID()
        let original = store.originalsFolderURL(propertyID: propertyID, sessionID: session.id)
            .appendingPathComponent("\(id.uuidString).jpg")
        try Data([1, 2, 3]).write(to: original)
        var metadata = try store.loadSessionMetadata(propertyID: propertyID, sessionID: session.id)
        metadata.shots = [historicalShot(propertyID: propertyID, sessionID: session.id, id: id)]
        try store.saveSessionMetadataAtomically(propertyID: propertyID, sessionID: session.id, metadata: metadata)
        return original.path
    }

    private func sources(store: LocalStore) -> FastLaneHistoricalReferenceSources {
        FastLaneHistoricalReferenceSources(
            sessions: LocalSessionCatalogReader(store: store),
            metadata: LocalSessionMetadataReader(store: store),
            files: LocalSessionFileLocator(store: store)
        )
    }

    private func guided(reference: String? = nil) -> GuidedShot {
        GuidedShot(
            title: "B1 N Overview", building: " B1 ", targetElevation: "North",
            detailType: "Overview", angleIndex: 1, referenceImagePath: reference
        )
    }

    func testFindsMatchingPhotoInCompletedSession() throws {
        let (root, store, propertyID, prior, current) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let original = try addHistoricalPhoto(store: store, propertyID: propertyID, session: prior)
        let result = LocalFastLaneHistoricalReferenceResolver().historicalGuidedPath(
            for: guided(), propertyID: propertyID,
            currentSessionID: current.id, sources: sources(store: store)
        )
        XCTAssertEqual(result, original)
    }

    func testExplicitMissingGuidedReferenceDoesNotShowOlderPhoto() throws {
        let (root, store, propertyID, prior, current) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try addHistoricalPhoto(store: store, propertyID: propertyID, session: prior)
        let result = LocalFastLaneHistoricalReferenceResolver().guidedPath(
            for: guided(reference: "/missing/replacement.jpg"),
            propertyID: propertyID, currentSessionID: current.id, sources: sources(store: store),
            resolveLocalPath: { _ in nil }, belongsToCurrentSession: { _ in false }
        )
        XCTAssertNil(result)
    }

    func testActiveIssueChoosesLatestAvailableHistoricalShot() throws {
        let (root, store, propertyID, prior, current) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let older = root.appendingPathComponent("older.jpg")
        let newer = root.appendingPathComponent("newer.jpg")
        let currentPhoto = root.appendingPathComponent("\(current.id.uuidString)-current.jpg")
        for url in [older, newer, currentPhoto] { try Data([1]).write(to: url) }
        let issue = Observation(
            propertyID: propertyID, statement: "Loose trim", status: .active,
            shots: [
                Shot(capturedAt: Date(timeIntervalSinceReferenceDate: 1), imageLocalIdentifier: older.path),
                Shot(capturedAt: Date(timeIntervalSinceReferenceDate: 2), imageLocalIdentifier: newer.path),
                Shot(capturedAt: Date(timeIntervalSinceReferenceDate: 3), imageLocalIdentifier: currentPhoto.path)
            ]
        )
        let result = LocalFastLaneHistoricalReferenceResolver().observationPath(
            for: issue, propertyID: propertyID, currentSessionID: current.id,
            sources: sources(store: store),
            resolveLocalPath: { candidate in
                candidate.flatMap { FileManager.default.fileExists(atPath: $0) ? $0 : nil }
            },
            belongsToCurrentSession: { $0.contains(current.id.uuidString) }
        )
        XCTAssertEqual(result, newer.path)
        _ = prior
    }
}
