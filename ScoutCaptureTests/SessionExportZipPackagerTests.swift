import XCTest
@testable import ScoutCapture

private struct FixedSessionExportZipPackager: SessionExportZipPackaging {
    func package(exportRoot: URL, filename: String, expectedPaths: Set<String>) throws -> SessionExportZipPackage {
        let url = exportRoot.appendingPathComponent(filename)
        let file = SessionExportZipFileWriteReceipt(temporaryURL: url, finalURL: url, temporarySize: 1, finalSize: 1)
        return SessionExportZipPackage(file: file, entryPaths: ["injected"], actualPaths: ["injected"])
    }
}

@MainActor
final class SessionExportZipPackagerTests: XCTestCase {
    private func packager(outputDirectory: URL) -> DefaultSessionExportZipPackager {
        DefaultSessionExportZipPackager(
            collector: LocalSessionExportZipEntryCollector(),
            encoder: StoredSessionExportZipEncoder(),
            writer: StagedSessionExportZipFileWriter(directory: outputDirectory),
            inspector: StoredSessionExportZipInspector(),
            integrityChecker: DefaultSessionExportZipIntegrityChecker()
        )
    }

    func testPackageCreatesCheckedArchiveFromStagedFiles() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("ExportPackager-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let exportRoot = root.appendingPathComponent("Property/Session", isDirectory: true)
        try FileManager.default.createDirectory(at: exportRoot.appendingPathComponent("Originals"), withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: exportRoot.appendingPathComponent("session.json"))
        try Data("valid".utf8).write(to: exportRoot.appendingPathComponent("validation.txt"))

        let result = try packager(outputDirectory: root).package(
            exportRoot: exportRoot,
            filename: "session.zip",
            expectedPaths: ["session.json", "validation.txt", "Originals/"]
        )

        XCTAssertTrue(FileManager.default.fileExists(atPath: result.file.finalURL.path))
        XCTAssertGreaterThan(result.file.finalSize, 0)
        XCTAssertEqual(result.actualPaths, ["session.json", "validation.txt", "Originals"])
    }

    func testPackageRejectsMissingRequiredFile() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("ExportPackager-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let exportRoot = root.appendingPathComponent("Property/Session", isDirectory: true)
        try FileManager.default.createDirectory(at: exportRoot, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: exportRoot.appendingPathComponent("session.json"))

        XCTAssertThrowsError(try packager(outputDirectory: root).package(
            exportRoot: exportRoot,
            filename: "session.zip",
            expectedPaths: ["session.json", "validation.txt"]
        )) { error in
            guard case SessionExportZipPackageError.integrityFailed = error else {
                return XCTFail("Expected missing-file rejection, got \(error)")
            }
        }
    }

    func testAppStateSuppliesInjectedPackager() throws {
        let suite = "ExportPackager-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(false, forKey: "supabase_enabled")
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent(suite, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            userDefaults: defaults,
            sessionExportZipPackager: FixedSessionExportZipPackager(),
            environment: [:],
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        let result = try app.makeSessionExportZipPackager().package(
            exportRoot: root, filename: "injected.zip", expectedPaths: []
        )
        XCTAssertEqual(result.file.finalURL.lastPathComponent, "injected.zip")
        XCTAssertEqual(result.entryPaths, ["injected"])
    }
}
