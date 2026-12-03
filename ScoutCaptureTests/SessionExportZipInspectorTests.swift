import XCTest
@testable import ScoutCapture

private struct FixedSessionExportZipInspector: SessionExportZipInspecting {
    func entryPaths(at url: URL) throws -> [String] { ["injected.txt"] }
}

@MainActor
final class SessionExportZipInspectorTests: XCTestCase {
    func testInspectorReadsEntriesWrittenBySharedEncoder() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("SessionExportZipInspector-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let archiveURL = root.appendingPathComponent("sample.zip")
        let entries = [
            StorageRoot.ExportZipEntry(path: "metadata/manifest.json", data: Data("{}".utf8), modifiedAt: .now),
            StorageRoot.ExportZipEntry(path: "photos/one.jpg", data: Data([1, 2, 3]), modifiedAt: .now),
        ]
        try StoredSessionExportZipEncoder().encode(entries: entries).write(to: archiveURL)

        XCTAssertEqual(try StoredSessionExportZipInspector().entryPaths(at: archiveURL),
                       ["metadata/manifest.json", "photos/one.jpg"])
    }

    func testInspectorDistinguishesMissingAndTruncatedEndRecord() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("SessionExportZipInspector-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let archiveURL = root.appendingPathComponent("invalid.zip")
        try Data("invalid".utf8).write(to: archiveURL)
        XCTAssertThrowsError(try StoredSessionExportZipInspector().entryPaths(at: archiveURL)) { error in
            guard case SessionExportZipInspectionError.endRecordMissing = error else {
                return XCTFail("Expected missing end record, got \(error)")
            }
        }
        try Data([0x50, 0x4B, 0x05, 0x06]).write(to: archiveURL)
        XCTAssertThrowsError(try StoredSessionExportZipInspector().entryPaths(at: archiveURL)) { error in
            guard case SessionExportZipInspectionError.endRecordTruncated = error else {
                return XCTFail("Expected truncated end record, got \(error)")
            }
        }
    }

    func testAppStateSuppliesInjectedInspector() throws {
        let suite = "SessionExportZipInspector-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(false, forKey: "supabase_enabled")
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent(suite, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            userDefaults: defaults,
            sessionExportZipInspector: FixedSessionExportZipInspector(),
            environment: [:],
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        XCTAssertEqual(try app.makeSessionExportZipInspector().entryPaths(at: root), ["injected.txt"])
    }
}
