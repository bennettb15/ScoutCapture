import XCTest
@testable import ScoutCapture

private struct FixedSessionExportZipFileWriter: SessionExportZipFileWriting {
    func write(_ data: Data, filename: String) throws -> SessionExportZipFileWriteReceipt {
        let url = URL(fileURLWithPath: "/injected/\(filename)")
        return SessionExportZipFileWriteReceipt(temporaryURL: url, finalURL: url, temporarySize: data.count, finalSize: data.count)
    }

    func writeAtomically(_ data: Data, filename: String) throws -> URL {
        URL(fileURLWithPath: "/injected/\(filename)")
    }
}

@MainActor
final class SessionExportZipFileWriterTests: XCTestCase {
    func testStagedWriterReplacesExistingArchive() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("SessionExportZipWriter-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let writer = StagedSessionExportZipFileWriter(directory: root)
        let filename = "export.zip"
        let oldData = Data("old".utf8)
        let newData = Data("new archive".utf8)

        _ = try writer.write(oldData, filename: filename)
        let receipt = try writer.write(newData, filename: filename)

        XCTAssertEqual(try Data(contentsOf: receipt.finalURL), newData)
        XCTAssertEqual(receipt.temporarySize, newData.count)
        XCTAssertEqual(receipt.finalSize, newData.count)
        XCTAssertFalse(FileManager.default.fileExists(atPath: receipt.temporaryURL.path))
    }

    func testEmptyArchiveIsRejected() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("SessionExportZipWriter-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        XCTAssertThrowsError(try StagedSessionExportZipFileWriter(directory: root).write(Data(), filename: "empty.zip")) { error in
            guard case SessionExportZipFileWriteError.temporaryWriteFailed = error else {
                return XCTFail("Expected an empty archive rejection, got \(error)")
            }
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("empty.zip").path))
    }

    func testAtomicWriterReplacesGalleryArchive() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("SessionExportZipWriter-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let writer = StagedSessionExportZipFileWriter(directory: root)
        let oldURL = try writer.writeAtomically(Data("old".utf8), filename: "gallery.zip")
        let newData = Data("replacement".utf8)

        let newURL = try writer.writeAtomically(newData, filename: "gallery.zip")

        XCTAssertEqual(oldURL, newURL)
        XCTAssertEqual(try Data(contentsOf: newURL), newData)
    }

    func testAppStateSuppliesInjectedWriter() throws {
        let suite = "SessionExportZipWriter-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(false, forKey: "supabase_enabled")
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent(suite, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            userDefaults: defaults,
            sessionExportZipFileWriter: FixedSessionExportZipFileWriter(),
            environment: [:],
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        let receipt = try app.makeSessionExportZipFileWriter().write(Data("abc".utf8), filename: "test.zip")
        XCTAssertEqual(receipt.finalURL.path, "/injected/test.zip")
        XCTAssertEqual(receipt.finalSize, 3)
        XCTAssertEqual(try app.makeSessionExportZipFileWriter().writeAtomically(Data(), filename: "gallery.zip").path,
                       "/injected/gallery.zip")
    }
}
