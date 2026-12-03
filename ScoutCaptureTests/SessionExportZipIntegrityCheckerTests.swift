import XCTest
@testable import ScoutCapture

private struct FixedSessionExportZipIntegrityChecker: SessionExportZipIntegrityChecking {
    func check(entryPaths: [String], expectedPaths: Set<String>, rootFolderName: String) -> SessionExportZipIntegrityResult {
        SessionExportZipIntegrityResult(actualPaths: ["injected"], missingPaths: [])
    }
}

@MainActor
final class SessionExportZipIntegrityCheckerTests: XCTestCase {
    func testRootedArchivePathsSatisfyRequiredExportFiles() {
        let result = DefaultSessionExportZipIntegrityChecker().check(
            entryPaths: [
                "Session/", "Session/session.json", "Session/validation.txt",
                "Session/Originals/", "Session/Originals/one.jpg"
            ],
            expectedPaths: ["session.json", "validation.txt", "Originals/", "Originals/one.jpg"],
            rootFolderName: "Session"
        )

        XCTAssertTrue(result.missingPaths.isEmpty)
        XCTAssertEqual(result.actualPaths,
                       ["session.json", "validation.txt", "Originals", "Originals/one.jpg"])
    }

    func testMissingOriginalIsReported() {
        let result = DefaultSessionExportZipIntegrityChecker().check(
            entryPaths: ["Session/session.json", "Session/Originals/"],
            expectedPaths: ["session.json", "Originals/", "Originals/two.jpg"],
            rootFolderName: "Session"
        )

        XCTAssertEqual(result.missingPaths, ["Originals/two.jpg"])
    }

    func testAppStateSuppliesInjectedChecker() throws {
        let suite = "SessionExportZipIntegrity-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(false, forKey: "supabase_enabled")
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent(suite, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            userDefaults: defaults,
            sessionExportZipIntegrityChecker: FixedSessionExportZipIntegrityChecker(),
            environment: [:],
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        let result = app.makeSessionExportZipIntegrityChecker().check(
            entryPaths: [], expectedPaths: ["missing"], rootFolderName: "Session"
        )
        XCTAssertTrue(result.missingPaths.isEmpty)
        XCTAssertEqual(result.actualPaths, ["injected"])
    }
}
