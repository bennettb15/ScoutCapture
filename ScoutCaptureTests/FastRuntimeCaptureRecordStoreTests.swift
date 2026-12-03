import XCTest
@testable import ScoutCapture

@MainActor
final class FastRuntimeCaptureRecordStoreTests: XCTestCase {
    func testOriginalAndIndexRoundTripPreservesShotAndDates() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("FastCaptureRecordStore-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = FileFastRuntimeCaptureRecordStore()
        let originalURL = root.appendingPathComponent("original.jpg")
        let metadataURL = root.appendingPathComponent("fast-lane-shots.json")
        let original = Data([0xFF, 0xD8, 0xFF, 0xD9])
        let capturedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let shot = FastRuntimeShotRecord(
            id: UUID(), sessionID: UUID(), propertyID: UUID(), orgID: UUID(),
            sessionType: .fullDocumentation, capturedAt: capturedAt,
            localFilePath: originalURL.path, originalRelativePath: "Originals/original.jpg",
            captureKind: "captured", firstCaptureKind: "captured", captureLocationMode: "Exterior",
            metadataContext: FastRuntimeCaptureMetadata(
                locationMode: "Exterior", building: "B1", elevation: "North", detailType: "Overview"
            )
        )

        XCTAssertTrue(try store.loadShotsForAppend(at: metadataURL).isEmpty)
        try store.writeOriginal(original, to: originalURL)
        try store.saveShots([shot], at: metadataURL)

        XCTAssertEqual(try Data(contentsOf: originalURL), original)
        XCTAssertTrue(store.originalFileInfo(at: originalURL).exists)
        XCTAssertEqual(store.originalFileInfo(at: originalURL).byteSize, original.count)
        XCTAssertFalse(store.originalFileInfo(at: root.appendingPathComponent("absent.jpg")).exists)
        XCTAssertEqual(try store.loadShotsForAppend(at: metadataURL), [shot])
        XCTAssertEqual(try store.loadShotsForCheckpoint(at: metadataURL), [shot])
    }

    func testAppendToleratesCorruptIndexButCheckpointRejectsIt() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("FastCaptureRecordStore-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let metadataURL = root.appendingPathComponent("fast-lane-shots.json")
        try Data("invalid json".utf8).write(to: metadataURL)
        let store = FileFastRuntimeCaptureRecordStore()

        XCTAssertTrue(try store.loadShotsForAppend(at: metadataURL).isEmpty)
        XCTAssertThrowsError(try store.loadShotsForCheckpoint(at: metadataURL))
    }

    func testRecoveryCopyPreservesExistingOriginal() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("FastCaptureRecoveryCopy-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appendingPathComponent("source.jpg")
        let destination = root.appendingPathComponent("destination.jpg")
        let store = FileFastRuntimeCaptureRecordStore()
        try Data("original".utf8).write(to: source)

        try store.copyOriginalIfAbsent(from: source, to: destination)
        XCTAssertEqual(try Data(contentsOf: destination), Data("original".utf8))
        try Data("updated".utf8).write(to: source)
        try store.copyOriginalIfAbsent(from: source, to: destination)
        XCTAssertEqual(try Data(contentsOf: destination), Data("original".utf8))
    }

    func testAppStateSuppliesInjectedStore() {
        let store = FileFastRuntimeCaptureRecordStore()
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("InjectedCaptureRecordStore-\(UUID().uuidString)", isDirectory: true)
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            fastRuntimeCaptureRecordStore: store,
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        XCTAssertTrue(app.makeFastRuntimeCaptureRecordStore() is FileFastRuntimeCaptureRecordStore)
    }
}
