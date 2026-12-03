import XCTest
@testable import ScoutCapture

private struct FixedSessionExportRootPreparer: SessionExportRootPreparing {
    let root: URL

    func createRoot(propertyFolderName: String, sessionID: UUID) throws -> URL { root }

    func prepareGalleryDirectories(in root: URL) throws -> SessionExportGalleryDirectories {
        SessionExportGalleryDirectories(
            originals: root.appendingPathComponent("fake-originals"),
            stamped: root.appendingPathComponent("fake-stamped")
        )
    }
}

@MainActor
final class SessionExportRootPreparerTests: XCTestCase {
    func testGalleryDirectoryPreparationCreatesBothFolders() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("ExportRootPreparer-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let directories = try LocalSessionExportRootPreparer().prepareGalleryDirectories(in: root)

        var originalIsDirectory: ObjCBool = false
        var stampedIsDirectory: ObjCBool = false
        XCTAssertTrue(FileManager.default.fileExists(atPath: directories.originals.path, isDirectory: &originalIsDirectory))
        XCTAssertTrue(FileManager.default.fileExists(atPath: directories.stamped.path, isDirectory: &stampedIsDirectory))
        XCTAssertTrue(originalIsDirectory.boolValue)
        XCTAssertTrue(stampedIsDirectory.boolValue)
    }

    func testAppStateSuppliesInjectedRootPreparer() throws {
        let suite = "ExportRootPreparer-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(false, forKey: "supabase_enabled")
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent(suite, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            userDefaults: defaults,
            sessionExportRootPreparer: FixedSessionExportRootPreparer(root: root),
            environment: [:],
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        let preparer = app.makeSessionExportRootPreparer()
        XCTAssertEqual(try preparer.createRoot(propertyFolderName: "property", sessionID: UUID()), root)
        XCTAssertEqual(try preparer.prepareGalleryDirectories(in: root).stamped.lastPathComponent, "fake-stamped")
    }
}
