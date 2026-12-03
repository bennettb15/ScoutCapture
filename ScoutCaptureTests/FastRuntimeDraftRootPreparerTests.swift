import XCTest
@testable import ScoutCapture

@MainActor
final class FastRuntimeDraftRootPreparerTests: XCTestCase {
    func testMovesTemporaryCaptureWithOriginalAndMetadata() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("FastDraftRoot-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let temporary = root.appendingPathComponent("temporary", isDirectory: true)
        let originals = temporary.appendingPathComponent("Originals", isDirectory: true)
        let metadata = temporary.appendingPathComponent("Metadata", isDirectory: true)
        try FileManager.default.createDirectory(at: originals, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: metadata, withIntermediateDirectories: true)
        try Data("photo".utf8).write(to: originals.appendingPathComponent("shot.jpg"))
        try Data("index".utf8).write(to: metadata.appendingPathComponent("fast-lane-shots.json"))
        let stable = root.appendingPathComponent("draft", isDirectory: true)

        try await FileFastRuntimeDraftRootPreparer().prepare(stableRoot: stable, temporaryRoot: temporary)

        XCTAssertFalse(FileManager.default.fileExists(atPath: temporary.path))
        XCTAssertEqual(try Data(contentsOf: stable.appendingPathComponent("Originals/shot.jpg")), Data("photo".utf8))
        XCTAssertEqual(try Data(contentsOf: stable.appendingPathComponent("Metadata/fast-lane-shots.json")), Data("index".utf8))
    }

    func testSameRootRetainsExistingCaptureAndEnsuresDirectories() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("FastDraftRoot-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let originals = root.appendingPathComponent("Originals", isDirectory: true)
        try FileManager.default.createDirectory(at: originals, withIntermediateDirectories: true)
        let photo = originals.appendingPathComponent("shot.jpg")
        try Data("photo".utf8).write(to: photo)

        try await FileFastRuntimeDraftRootPreparer().prepare(stableRoot: root, temporaryRoot: root)

        XCTAssertEqual(try Data(contentsOf: photo), Data("photo".utf8))
        XCTAssertTrue(FileManager.default.fileExists(atPath: root.appendingPathComponent("Metadata").path))
    }

    func testAppStateSuppliesInjectedPreparer() {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("InjectedFastDraftRoot-\(UUID().uuidString)", isDirectory: true)
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            fastRuntimeDraftRootPreparer: FileFastRuntimeDraftRootPreparer(),
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        XCTAssertTrue(app.makeFastRuntimeDraftRootPreparer() is FileFastRuntimeDraftRootPreparer)
    }
}
