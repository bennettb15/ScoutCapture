import XCTest
@testable import ScoutCapture

@MainActor
final class FastRuntimeDraftCandidateReaderTests: XCTestCase {
    func testFindsOnlyDraftFoldersWithReadableIndexAndOriginals() throws {
        let propertyRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("FastDraftCandidates-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: propertyRoot) }
        let context = ActiveCaptureContext(
            sessionID: UUID(), propertyID: UUID(), orgID: UUID(),
            sessionType: .fullDocumentation, ownerUserID: UUID(), ownerEmail: nil,
            ownerDeviceID: "test-device", createdAt: Date(), status: .draft, statusReason: nil
        )
        let root = propertyRoot.appendingPathComponent(context.sessionID.uuidString, isDirectory: true)
        try FileFastRuntimeCaptureContextStore().prepare(at: root, context: context)
        let original = root.appendingPathComponent("Originals/photo.jpg")
        let metadata = root.appendingPathComponent("Metadata/fast-lane-shots.json")
        let shot = FastRuntimeShotRecord(
            id: UUID(), sessionID: context.sessionID, propertyID: context.propertyID,
            orgID: context.orgID, sessionType: .fullDocumentation, capturedAt: Date(),
            localFilePath: original.path, originalRelativePath: "Originals/photo.jpg",
            captureKind: "captured", firstCaptureKind: "captured", captureLocationMode: "Exterior",
            metadataContext: FastRuntimeCaptureMetadata(
                locationMode: "Exterior", building: "B1", elevation: "North", detailType: "Overview"
            )
        )
        try FileFastRuntimeCaptureRecordStore().saveShots([shot], at: metadata)
        let reader = FileFastRuntimeDraftCandidateReader()

        XCTAssertTrue(reader.readCandidates(at: propertyRoot).isEmpty)
        try Data([1, 2, 3]).write(to: original)
        let candidates = reader.readCandidates(at: propertyRoot)
        XCTAssertEqual(candidates.count, 1)
        XCTAssertEqual(candidates.first?.context.sessionID, context.sessionID)
        XCTAssertEqual(candidates.first?.shots.map(\.id), [shot.id])
        XCTAssertEqual(candidates.first?.metadataURL.path, metadata.path)

        try Data("bad json".utf8).write(to: metadata)
        XCTAssertTrue(reader.readCandidates(at: propertyRoot).isEmpty)
    }

    func testAppStateSuppliesInjectedReader() {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("InjectedDraftCandidateReader-\(UUID().uuidString)", isDirectory: true)
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            fastRuntimeDraftCandidateReader: FileFastRuntimeDraftCandidateReader(),
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        XCTAssertTrue(app.makeFastRuntimeDraftCandidateReader().readCandidates(at: root).isEmpty)
    }
}
