import XCTest
@testable import ScoutCapture

@MainActor
final class MediaRecoveryLocalFileResolverTests: XCTestCase {
    private func fixture() throws -> (root: URL, store: LocalStore, propertyID: UUID, sessionID: UUID) {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("MediaRecoveryResolver-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let store = LocalStore(testStorageRootURL: root)
        let orgID = UUID()
        _ = try store.createOrganization(Organization(id: orgID, name: "Recovery Test"))
        let property = try store.createProperty(Property(
            orgId: orgID, folderId: "recovery-test", name: "Recovery Test", address: "100 Test Way"
        ))
        let session = try store.upsertSession(Session(propertyID: property.id, status: .draft))
        try store.ensureSessionFileStorage(propertyID: property.id, sessionID: session.id)
        return (root, store, property.id, session.id)
    }

    private func shot(propertyID: UUID, sessionID: UUID, filename: String, relativePath: String) -> ShotMetadata {
        ShotMetadata(
            shotID: UUID(), propertyID: propertyID, sessionID: sessionID,
            createdAt: Date(), updatedAt: Date(), building: "B1", elevation: "North",
            detailType: "Overview", angleIndex: 1, shotKey: "b1|north|overview|1",
            isGuided: true, isFlagged: false, issueID: nil, issueStatus: nil,
            noteText: nil, noteCategory: nil, originalFilename: filename,
            originalRelativePath: relativePath, originalByteSize: nil,
            stampedFilename: nil, stampedRelativePath: nil, captureMode: nil,
            lens: nil, exifOrientation: nil, latitude: nil, longitude: nil,
            accuracyMeters: nil, imageWidth: nil, imageHeight: nil
        )
    }

    func testResolvesCurrentSessionRelativeOriginalForInspectionAndRetry() throws {
        let fixture = try fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let original = fixture.store.originalsFolderURL(propertyID: fixture.propertyID, sessionID: fixture.sessionID)
            .appendingPathComponent("photo.jpg")
        try Data([1, 2, 3]).write(to: original)
        let item = shot(propertyID: fixture.propertyID, sessionID: fixture.sessionID,
                        filename: "photo.jpg", relativePath: "Originals/photo.jpg")
        let resolver = LocalMediaRecoveryFileResolver(store: fixture.store)
        XCTAssertEqual(resolver.resolve(propertyID: fixture.propertyID, sessionID: fixture.sessionID, shot: item), original)
        XCTAssertTrue(resolver.exists(propertyID: fixture.propertyID, sessionID: fixture.sessionID, shot: item))
    }

    func testFallsBackToSafeOriginalFilenameWhenSavedRelativePathIsStale() throws {
        let fixture = try fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let original = fixture.store.originalsFolderURL(propertyID: fixture.propertyID, sessionID: fixture.sessionID)
            .appendingPathComponent("photo.jpg")
        try Data([4]).write(to: original)
        let item = shot(propertyID: fixture.propertyID, sessionID: fixture.sessionID,
                        filename: "old/device/photo.jpg", relativePath: "Originals/missing.jpg")
        let resolver = LocalMediaRecoveryFileResolver(store: fixture.store)
        XCTAssertEqual(resolver.resolve(propertyID: fixture.propertyID, sessionID: fixture.sessionID, shot: item), original)
        XCTAssertTrue(resolver.exists(propertyID: fixture.propertyID, sessionID: fixture.sessionID, shot: item))
    }

    func testMissingOriginalBlocksRecovery() throws {
        let fixture = try fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let item = shot(propertyID: fixture.propertyID, sessionID: fixture.sessionID,
                        filename: "missing.jpg", relativePath: "Originals/missing.jpg")
        let resolver = LocalMediaRecoveryFileResolver(store: fixture.store)
        XCTAssertNil(resolver.resolve(propertyID: fixture.propertyID, sessionID: fixture.sessionID, shot: item))
        XCTAssertFalse(resolver.exists(propertyID: fixture.propertyID, sessionID: fixture.sessionID, shot: item))
    }
}
