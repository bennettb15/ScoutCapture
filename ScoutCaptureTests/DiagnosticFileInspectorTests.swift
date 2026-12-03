import XCTest
@testable import ScoutCapture

private struct StubDiagnosticFileInspector: DiagnosticFileInspecting {
    func fileExists(_ url: URL) -> Bool { true }
    func readDataIfPresent(_ url: URL) -> Data? { Data("stub".utf8) }
    func regularFileDataRecursively(at root: URL) -> [(relativePath: String, data: Data)] { [] }
    func inspect(_ url: URL) -> DiagnosticFileSnapshot {
        DiagnosticFileSnapshot(exists: true, sizeBytes: 7, rawText: "stub")
    }
    func readText(_ url: URL) throws -> String { "stub" }
}

@MainActor
final class DiagnosticFileInspectorTests: XCTestCase {
    func testLocalInspectorDistinguishesMissingAndReadableFiles() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("DiagnosticInspector-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("session.json")
        let missing = root.appendingPathComponent("missing.json")
        try Data("{\"shotKey\":1}".utf8).write(to: file)
        let inspector = LocalDiagnosticFileInspector()

        XCTAssertFalse(inspector.fileExists(missing))
        XCTAssertNil(inspector.readDataIfPresent(missing))
        XCTAssertNil(inspector.inspect(missing).rawText)
        XCTAssertTrue(inspector.fileExists(file))
        XCTAssertEqual(inspector.readDataIfPresent(file), Data("{\"shotKey\":1}".utf8))
        XCTAssertEqual(inspector.inspect(file).sizeBytes, 13)
        XCTAssertEqual(inspector.inspect(file).rawText, "{\"shotKey\":1}")
        XCTAssertEqual(try inspector.readText(file), "{\"shotKey\":1}")
        XCTAssertEqual(inspector.regularFileDataRecursively(at: root).map { $0.relativePath }, ["session.json"])
    }

    func testAppStateSuppliesInjectedInspector() {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("InjectedDiagnosticInspector-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            diagnosticFileInspector: StubDiagnosticFileInspector(),
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        XCTAssertEqual(app.makeDiagnosticFileInspector().inspect(root).rawText, "stub")
    }
}
