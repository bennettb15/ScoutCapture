import XCTest
@testable import ScoutCapture

private struct FixedSessionExportZipEntryCollector: SessionExportZipEntryCollecting {
    func entries(in exportRoot: URL) throws -> [StorageRoot.ExportZipEntry] {
        [StorageRoot.ExportZipEntry(path: "injected.txt", data: Data("fake".utf8), modifiedAt: nil)]
    }
}

@MainActor
final class SessionExportZipEntryCollectorTests: XCTestCase {
    func testCollectorUsesPropertyPrefixAndIncludesEmptyDirectory() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("ExportZipEntries-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let exportRoot = root.appendingPathComponent("Property/Session", isDirectory: true)
        let originals = exportRoot.appendingPathComponent("Originals", isDirectory: true)
        try FileManager.default.createDirectory(at: originals, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: exportRoot.appendingPathComponent("session.json"))

        let entries = try LocalSessionExportZipEntryCollector().entries(in: exportRoot)

        XCTAssertEqual(entries.map(\.path), ["Property/Originals/", "Property/session.json"])
        XCTAssertEqual(entries.last?.data, Data("{}".utf8))
    }

    func testAppStateSuppliesInjectedCollector() throws {
        let suite = "ExportZipEntries-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(false, forKey: "supabase_enabled")
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent(suite, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            userDefaults: defaults,
            sessionExportZipEntryCollector: FixedSessionExportZipEntryCollector(),
            environment: [:],
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        XCTAssertEqual(try app.makeSessionExportZipEntryCollector().entries(in: root).map(\.path),
                       ["injected.txt"])
    }
}
