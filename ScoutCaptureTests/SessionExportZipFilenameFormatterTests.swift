import XCTest
@testable import ScoutCapture

private struct FixedSessionExportZipFilenameFormatter: SessionExportZipFilenameFormatting {
    func filename(propertyName: String, propertyID: UUID?, sessionID: UUID?, style: SessionExportZipFilenameStyle) -> String {
        "injected.zip"
    }
}

@MainActor
final class SessionExportZipFilenameFormatterTests: XCTestCase {
    func testCameraAndPendingStylesPreserveTheirSpacingRules() {
        let formatter = DefaultSessionExportZipFilenameFormatter()
        let propertyID = UUID(uuidString: "12345678-0000-0000-0000-000000000000")!
        let sessionID = UUID(uuidString: "ABCDEF12-0000-0000-0000-000000000000")!
        let name = "  House/West:  Wing\tA\nB  "

        XCTAssertEqual(formatter.filename(propertyName: name, propertyID: propertyID,
                                          sessionID: sessionID, style: .cameraAndGallery),
                       "House-West-  Wing A B_12345678_ABCDEF12.zip")
        XCTAssertEqual(formatter.filename(propertyName: name, propertyID: propertyID,
                                          sessionID: sessionID, style: .pendingExport),
                       "House-West- Wing A B_12345678_ABCDEF12.zip")
    }

    func testEmptyPropertyNameUsesFallback() {
        let formatter = DefaultSessionExportZipFilenameFormatter()
        let result = formatter.filename(propertyName: " \n ", propertyID: nil,
                                        sessionID: UUID(uuidString: "ABCDEF12-0000-0000-0000-000000000000"),
                                        style: .cameraAndGallery)
        XCTAssertEqual(result, "ScoutCapture-Export_unknown_ABCDEF12.zip")
    }

    func testAppStateSuppliesInjectedFormatter() throws {
        let suite = "ExportZipFilename-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(false, forKey: "supabase_enabled")
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent(suite, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            userDefaults: defaults,
            sessionExportZipFilenameFormatter: FixedSessionExportZipFilenameFormatter(),
            environment: [:],
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        XCTAssertEqual(app.makeSessionExportZipFilenameFormatter().filename(
            propertyName: "anything", propertyID: nil, sessionID: nil, style: .pendingExport
        ), "injected.zip")
    }
}
