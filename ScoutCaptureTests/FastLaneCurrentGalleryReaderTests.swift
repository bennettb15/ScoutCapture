import XCTest
@testable import ScoutCapture

@MainActor
final class FastLaneCurrentGalleryReaderTests: XCTestCase {
    private func fixture() throws -> (URL, LocalStore, ActiveCaptureContext) {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("CurrentGalleryReader-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(
            at: root.appendingPathComponent("Metadata", isDirectory: true),
            withIntermediateDirectories: true
        )
        let store = LocalStore(testStorageRootURL: root)
        let context = ActiveCaptureContext(
            sessionID: UUID(), propertyID: UUID(), orgID: UUID(),
            sessionType: .fullDocumentation, ownerUserID: UUID(), ownerEmail: nil,
            ownerDeviceID: "test-device", createdAt: Date(), status: .draft, statusReason: nil
        )
        return (root, store, context)
    }

    private func shot(
        id: UUID = UUID(),
        context: ActiveCaptureContext,
        sessionID: UUID? = nil,
        propertyID: UUID? = nil,
        capturedAt: Date,
        path: String,
        issueID: UUID? = nil
    ) -> AppState.FastRuntimePrototypeShotRecord {
        AppState.FastRuntimePrototypeShotRecord(
            id: id,
            sessionID: sessionID ?? context.sessionID,
            propertyID: propertyID ?? context.propertyID,
            orgID: context.orgID,
            sessionType: context.sessionType,
            capturedAt: capturedAt,
            localFilePath: path,
            originalRelativePath: "Originals/\(id.uuidString).jpg",
            captureKind: "captured",
            firstCaptureKind: "captured",
            captureLocationMode: "Exterior",
            metadataContext: AppState.FastRuntimeCaptureMetadataContext(
                locationMode: "Exterior", building: "B1", elevation: "North",
                detailType: "Overview", angleIndex: 1,
                isFlagged: issueID != nil, issueID: issueID
            )
        )
    }

    private func write(
        _ shots: [AppState.FastRuntimePrototypeShotRecord],
        to root: URL
    ) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(shots).write(
            to: root.appendingPathComponent("Metadata/fast-lane-shots.json"),
            options: .atomic
        )
    }

    func testCurrentGalleryKeepsSessionCountWhenAnOriginalIsMissing() throws {
        let (root, store, context) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let photo = root.appendingPathComponent("visible.jpg")
        try Data([1, 2, 3]).write(to: photo)
        let first = shot(context: context, capturedAt: Date(timeIntervalSinceReferenceDate: 10), path: photo.path)
        let missing = shot(context: context, capturedAt: Date(timeIntervalSinceReferenceDate: 20), path: root.appendingPathComponent("missing.jpg").path)
        let otherSession = shot(context: context, sessionID: UUID(), capturedAt: Date(), path: photo.path)
        let otherProperty = shot(context: context, propertyID: UUID(), capturedAt: Date(), path: photo.path)
        try write([missing, otherSession, first, otherProperty], to: root)

        let result = LocalFastLaneCurrentGalleryReader(localStore: store).load(
            context: context, storageRoot: root
        )
        XCTAssertEqual(result.shots.map(\.id), [first.id, missing.id])
        XCTAssertEqual(result.items.map { $0.shot.id }, [first.id])
        XCTAssertEqual(result.items.first?.asset.fileURL.path, photo.path)
    }

    func testPunchlistGalleryOnlyIncludesIssueLinkedShots() throws {
        let (root, store, base) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let context = ActiveCaptureContext(
            sessionID: base.sessionID, propertyID: base.propertyID, orgID: base.orgID,
            sessionType: .punchlistVisit, ownerUserID: base.ownerUserID,
            ownerEmail: nil, ownerDeviceID: "test-device",
            createdAt: Date(), status: .draft, statusReason: nil
        )
        let photo = root.appendingPathComponent("visible.jpg")
        try Data([1]).write(to: photo)
        let free = shot(context: context, capturedAt: Date(), path: photo.path)
        let flagged = shot(context: context, capturedAt: Date(), path: photo.path, issueID: UUID())
        try write([free, flagged], to: root)

        let result = LocalFastLaneCurrentGalleryReader(localStore: store).load(
            context: context, storageRoot: root
        )
        XCTAssertEqual(result.shots.map(\.id), [flagged.id])
        XCTAssertEqual(result.items.map { $0.shot.id }, [flagged.id])
    }

    func testMissingIndexReturnsEmptySnapshot() throws {
        let (root, store, context) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let result = LocalFastLaneCurrentGalleryReader(localStore: store).load(
            context: context, storageRoot: root
        )
        XCTAssertTrue(result.shots.isEmpty)
        XCTAssertTrue(result.items.isEmpty)
    }
}
