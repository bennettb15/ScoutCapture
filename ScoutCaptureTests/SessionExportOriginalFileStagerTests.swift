import XCTest
@testable import ScoutCapture

private struct FixedSessionExportOriginalFileStager: SessionExportOriginalFileStaging {
    func stage(_ originals: [SessionExportOriginalFile], in exportRoot: URL) throws -> Set<String> {
        ["Originals/injected.jpg"]
    }

    func stageGalleryCopies(_ originals: [SessionExportOriginalFile], originalsRoot: URL, stampedRoot: URL) throws {}
}

@MainActor
final class SessionExportOriginalFileStagerTests: XCTestCase {
    func testStageCopiesPhotoAndPreservesModificationDate() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("ExportOriginalStager-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appendingPathComponent("source.jpg")
        let exportRoot = root.appendingPathComponent("export", isDirectory: true)
        let photo = Data([0xFF, 0xD8, 0xFF, 0xD9])
        let modifiedAt = Date(timeIntervalSince1970: 1_700_000_000)
        try photo.write(to: source)
        try FileManager.default.setAttributes([.modificationDate: modifiedAt], ofItemAtPath: source.path)

        let paths = try LocalSessionExportOriginalFileStager().stage(
            [SessionExportOriginalFile(filename: "one.jpg", sourceURL: source)], in: exportRoot
        )

        let destination = exportRoot.appendingPathComponent("Originals/one.jpg")
        XCTAssertEqual(paths, ["Originals/", "Originals/one.jpg"])
        XCTAssertEqual(try Data(contentsOf: destination), photo)
        let attributes = try FileManager.default.attributesOfItem(atPath: destination.path)
        let destinationDate = try XCTUnwrap(attributes[.modificationDate] as? Date)
        XCTAssertEqual(destinationDate.timeIntervalSince1970, modifiedAt.timeIntervalSince1970, accuracy: 1)
    }

    func testEmptyStageStillCreatesOriginalsFolder() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("ExportOriginalStager-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let paths = try LocalSessionExportOriginalFileStager().stage([], in: root)

        XCTAssertEqual(paths, ["Originals/"])
        var isDirectory: ObjCBool = false
        XCTAssertTrue(FileManager.default.fileExists(atPath: root.appendingPathComponent("Originals").path,
                                                     isDirectory: &isDirectory))
        XCTAssertTrue(isDirectory.boolValue)
    }

    func testGalleryStageWritesMatchingOriginalAndStampedCopies() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("ExportOriginalStager-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appendingPathComponent("source.jpg")
        let originalsRoot = root.appendingPathComponent("Originals", isDirectory: true)
        let stampedRoot = root.appendingPathComponent("Stamped", isDirectory: true)
        try FileManager.default.createDirectory(at: originalsRoot, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: stampedRoot, withIntermediateDirectories: true)
        let photo = Data([0xFF, 0xD8, 0xFF, 0xD9])
        try photo.write(to: source)

        try LocalSessionExportOriginalFileStager().stageGalleryCopies(
            [SessionExportOriginalFile(filename: "one.jpg", sourceURL: source)],
            originalsRoot: originalsRoot,
            stampedRoot: stampedRoot
        )

        XCTAssertEqual(try Data(contentsOf: originalsRoot.appendingPathComponent("one.jpg")), photo)
        XCTAssertEqual(try Data(contentsOf: stampedRoot.appendingPathComponent("one.jpg")), photo)
    }

    func testAppStateSuppliesInjectedStager() throws {
        let suite = "ExportOriginalStager-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(false, forKey: "supabase_enabled")
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent(suite, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            userDefaults: defaults,
            sessionExportOriginalFileStager: FixedSessionExportOriginalFileStager(),
            environment: [:],
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        XCTAssertEqual(try app.makeSessionExportOriginalFileStager().stage([], in: root),
                       ["Originals/injected.jpg"])
    }
}
