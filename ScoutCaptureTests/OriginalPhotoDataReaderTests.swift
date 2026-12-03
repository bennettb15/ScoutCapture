import XCTest
@testable import ScoutCapture

private struct FixedOriginalPhotoDataReader: OriginalPhotoDataReading {
    func data(for localIdentifier: String) -> Data? { Data("injected".utf8) }
}

@MainActor
final class OriginalPhotoDataReaderTests: XCTestCase {
    func testReaderLoadsLocalOriginalAndHandlesMissingPath() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("OriginalPhotoReader-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let photoURL = root.appendingPathComponent("one.jpg")
        let photo = Data([0xFF, 0xD8, 0xFF, 0xD9])
        try photo.write(to: photoURL)
        let reader = LocalOriginalPhotoDataReader()

        XCTAssertEqual(reader.data(for: " \(photoURL.path)\n"), photo)
        XCTAssertNil(reader.data(for: "  "))
        XCTAssertNil(reader.data(for: root.appendingPathComponent("missing.jpg").path))
    }

    func testAppStateSuppliesInjectedReader() throws {
        let suite = "OriginalPhotoReader-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(false, forKey: "supabase_enabled")
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent(suite, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            userDefaults: defaults,
            originalPhotoDataReader: FixedOriginalPhotoDataReader(),
            environment: [:],
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        XCTAssertEqual(app.makeOriginalPhotoDataReader().data(for: "anything"), Data("injected".utf8))
    }
}
