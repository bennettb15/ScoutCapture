import XCTest
@testable import ScoutCapture

private enum InjectedArtifactWriterError: Error { case called }

private struct FailingSessionExportArtifactFileWriter: SessionExportArtifactFileWriting {
    func write(sessionData: Data, validationData: Data,
               csvFiles: [(filename: String, data: Data)], in exportRoot: URL) throws {
        throw InjectedArtifactWriterError.called
    }
}

@MainActor
final class SessionExportArtifactFileWriterTests: XCTestCase {
    func testWriterCreatesSessionValidationAndCSVFiles() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("ExportArtifacts-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let sessionData = Data("{\"session\":1}".utf8)
        let validationData = Data("valid".utf8)
        let csvData = Data("id\n1\n".utf8)

        try LocalSessionExportArtifactFileWriter().write(
            sessionData: sessionData,
            validationData: validationData,
            csvFiles: [(filename: "shots.csv", data: csvData)],
            in: root
        )

        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("session.json")), sessionData)
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("validation.txt")), validationData)
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("shots.csv")), csvData)
    }

    func testAppStateSuppliesInjectedWriter() throws {
        let suite = "ExportArtifacts-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(false, forKey: "supabase_enabled")
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent(suite, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            userDefaults: defaults,
            sessionExportArtifactFileWriter: FailingSessionExportArtifactFileWriter(),
            environment: [:],
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        XCTAssertThrowsError(try app.makeSessionExportArtifactFileWriter().write(
            sessionData: Data(), validationData: Data(), csvFiles: [], in: root
        )) { error in
            guard case InjectedArtifactWriterError.called = error else {
                return XCTFail("Expected the injected writer, got \(error)")
            }
        }
    }
}
