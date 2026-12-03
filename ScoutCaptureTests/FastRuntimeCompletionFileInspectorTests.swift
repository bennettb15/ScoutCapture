import XCTest
@testable import ScoutCapture

@MainActor
final class FastRuntimeCompletionFileInspectorTests: XCTestCase {
    func testPrefersDirectOriginalThenUsesDraftRelativeFallback() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("FastCompletionFiles-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let originals = root.appendingPathComponent("Originals", isDirectory: true)
        try FileManager.default.createDirectory(at: originals, withIntermediateDirectories: true)
        let relative = originals.appendingPathComponent("photo.jpg")
        let direct = root.appendingPathComponent("direct.jpg")
        try Data([1, 2, 3]).write(to: relative)
        try Data([1, 2, 3, 4, 5]).write(to: direct)
        let inspector = LocalFastRuntimeCompletionFileInspector()

        XCTAssertTrue(inspector.pathExists(root))
        XCTAssertNotNil(inspector.modificationDate(direct))
        XCTAssertFalse(inspector.pathExists(root.appendingPathComponent("absent")))
        XCTAssertNil(inspector.modificationDate(root.appendingPathComponent("absent")))

        let preferred = inspector.inspectOriginal(
            localPath: direct.path, relativePath: "Originals/photo.jpg", root: root
        )
        XCTAssertEqual(preferred.resolvedURL?.path, direct.path)
        XCTAssertEqual(preferred.byteSize, 5)
        XCTAssertFalse(preferred.usedRelativePath)

        let fallback = inspector.inspectOriginal(
            localPath: root.appendingPathComponent("missing.jpg").path,
            relativePath: "Originals/photo.jpg", root: root
        )
        XCTAssertEqual(fallback.resolvedURL?.path, relative.path)
        XCTAssertEqual(fallback.byteSize, 3)
        XCTAssertTrue(fallback.usedRelativePath)

        let missing = inspector.inspectOriginal(
            localPath: root.appendingPathComponent("missing.jpg").path,
            relativePath: "Originals/absent.jpg", root: root
        )
        XCTAssertNil(missing.resolvedURL)
        XCTAssertNil(missing.byteSize)
    }

    func testCompletionDryRunUsesRelativeOriginalAndReportsItsBytes() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("FastCompletionDryRun-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let metadata = root.appendingPathComponent("Metadata", isDirectory: true)
        let originals = root.appendingPathComponent("Originals", isDirectory: true)
        try FileManager.default.createDirectory(at: metadata, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: originals, withIntermediateDirectories: true)
        let original = originals.appendingPathComponent("photo.jpg")
        try Data([1, 2, 3, 4]).write(to: original)
        let context = ActiveCaptureContext(
            sessionID: UUID(), propertyID: UUID(), orgID: UUID(),
            sessionType: .punchlistVisit, ownerUserID: UUID(), ownerEmail: nil,
            ownerDeviceID: "test-device", createdAt: Date(), status: .draft, statusReason: nil
        )
        let shot = FastRuntimeShotRecord(
            id: UUID(), sessionID: context.sessionID, propertyID: context.propertyID,
            orgID: context.orgID, sessionType: .punchlistVisit, capturedAt: Date(),
            localFilePath: root.appendingPathComponent("missing.jpg").path,
            originalRelativePath: "Originals/photo.jpg", captureKind: "captured",
            firstCaptureKind: "captured", captureLocationMode: "Exterior",
            metadataContext: FastRuntimeCaptureMetadata(
                locationMode: "Exterior", building: "B1", elevation: "North", detailType: "Overview"
            )
        )
        try FileFastRuntimeCaptureRecordStore().saveShots(
            [shot], at: metadata.appendingPathComponent("fast-lane-shots.json")
        )
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root.appendingPathComponent("local")),
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        let result = await app.runFastRuntimeCompleteDryRun(
            context: context, storageRoot: root, capturedPhotoCount: 1
        )

        XCTAssertTrue(result.isValid, "\(result.missingFields)")
        XCTAssertEqual(result.totalBytes, 4)
        XCTAssertEqual(result.shots.first?.resolvedLocalFilePath, original.path)
        XCTAssertTrue(result.warnings.contains { $0.contains("resolved from originalRelativePath") })
    }
}
