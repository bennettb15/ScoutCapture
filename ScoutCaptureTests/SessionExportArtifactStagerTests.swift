import XCTest
@testable import ScoutCapture

private struct TestSessionExportRootPreparer: SessionExportRootPreparing {
    let root: URL

    func createRoot(propertyFolderName: String, sessionID: UUID) throws -> URL {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    func prepareGalleryDirectories(in root: URL) throws -> SessionExportGalleryDirectories {
        let directories = SessionExportGalleryDirectories(
            originals: root.appendingPathComponent("Originals"),
            stamped: root.appendingPathComponent("Stamped")
        )
        try FileManager.default.createDirectory(at: directories.originals, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: directories.stamped, withIntermediateDirectories: true)
        return directories
    }
}

private struct FixedSessionExportArtifactStager: SessionExportArtifactStaging {
    func stage(_ request: SessionExportArtifactStagingRequest,
               progress: ((SessionExportArtifactStagingPhase) -> Void)?) throws -> SessionExportArtifactStagingResult {
        SessionExportArtifactStagingResult(
            root: URL(fileURLWithPath: "/injected/export"), expectedPaths: ["injected.txt"]
        )
    }

    func stageGallery(_ request: SessionExportArtifactStagingRequest) throws -> SessionExportArtifactStagingResult {
        SessionExportArtifactStagingResult(
            root: URL(fileURLWithPath: "/injected/gallery"), expectedPaths: ["injected-gallery.txt"]
        )
    }
}

@MainActor
final class SessionExportArtifactStagerTests: XCTestCase {
    private func request(source: URL, validationPassed: Bool = true) -> SessionExportArtifactStagingRequest {
        SessionExportArtifactStagingRequest(
            propertyFolderName: "Property",
            sessionID: UUID(),
            originalFiles: [SessionExportOriginalFile(filename: "one.jpg", sourceURL: source)],
            sessionData: Data("{}".utf8),
            validationData: Data("validation message".utf8),
            csvFiles: [(filename: "shots.csv", data: Data("id\n1\n".utf8))],
            validationPassed: validationPassed
        )
    }

    func testStandardStageWritesFilesAndReportsProgress() throws {
        let base = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("ExportStage-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: base) }
        let source = base.appendingPathComponent("source.jpg")
        try Data([1, 2, 3]).write(to: source)
        let root = base.appendingPathComponent("export", isDirectory: true)
        let stager = DefaultSessionExportArtifactStager(
            rootPreparer: TestSessionExportRootPreparer(root: root),
            originalStager: LocalSessionExportOriginalFileStager(),
            artifactWriter: LocalSessionExportArtifactFileWriter()
        )
        var phases: [String] = []

        let result = try stager.stage(request(source: source)) { phase in
            phases.append(phase == .originals ? "originals" : "sessionData")
        }

        XCTAssertEqual(phases, ["originals", "sessionData"])
        XCTAssertEqual(result.root, root)
        XCTAssertTrue(result.expectedPaths.contains("Originals/one.jpg"))
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("Originals/one.jpg")), Data([1, 2, 3]))
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("session.json")), Data("{}".utf8))
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("shots.csv")), Data("id\n1\n".utf8))
    }

    func testValidationFailureKeepsWrittenExplanationAndStopsBeforeZip() throws {
        let base = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("ExportStage-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: base) }
        let source = base.appendingPathComponent("source.jpg")
        try Data([1]).write(to: source)
        let root = base.appendingPathComponent("export", isDirectory: true)
        let stager = DefaultSessionExportArtifactStager(
            rootPreparer: TestSessionExportRootPreparer(root: root),
            originalStager: LocalSessionExportOriginalFileStager(),
            artifactWriter: LocalSessionExportArtifactFileWriter()
        )
        var phases: [String] = []

        XCTAssertThrowsError(try stager.stage(request(source: source, validationPassed: false)) { phase in
            phases.append(phase == .originals ? "originals" : "sessionData")
        }) { error in
            guard case SessionExportArtifactStagingError.validationFailed(let message) = error else {
                return XCTFail("Expected validation failure, got \(error)")
            }
            XCTAssertEqual(message, "validation message")
        }
        XCTAssertEqual(phases, ["originals"])
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("validation.txt")), Data("validation message".utf8))
    }

    func testGalleryStageWritesOriginalAndStampedCopies() throws {
        let base = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("ExportGalleryStage-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: base) }
        let source = base.appendingPathComponent("source.jpg")
        let photo = Data([1, 2, 3])
        try photo.write(to: source)
        let root = base.appendingPathComponent("export", isDirectory: true)
        let stager = DefaultSessionExportArtifactStager(
            rootPreparer: TestSessionExportRootPreparer(root: root),
            originalStager: LocalSessionExportOriginalFileStager(),
            artifactWriter: LocalSessionExportArtifactFileWriter()
        )

        let result = try stager.stageGallery(request(source: source))

        XCTAssertEqual(result.root, root)
        XCTAssertTrue(result.expectedPaths.contains("Stamped/one.jpg"))
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("Originals/one.jpg")), photo)
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("Stamped/one.jpg")), photo)
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("validation.txt")), Data("validation message".utf8))
    }

    func testGalleryValidationFailureStopsBeforePhotoCopies() throws {
        let base = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("ExportGalleryStage-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: base) }
        let source = base.appendingPathComponent("source.jpg")
        try Data([1]).write(to: source)
        let root = base.appendingPathComponent("export", isDirectory: true)
        let stager = DefaultSessionExportArtifactStager(
            rootPreparer: TestSessionExportRootPreparer(root: root),
            originalStager: LocalSessionExportOriginalFileStager(),
            artifactWriter: LocalSessionExportArtifactFileWriter()
        )

        XCTAssertThrowsError(try stager.stageGallery(request(source: source, validationPassed: false))) { error in
            guard case SessionExportArtifactStagingError.validationFailed(let message) = error else {
                return XCTFail("Expected validation failure, got \(error)")
            }
            XCTAssertEqual(message, "validation message")
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: root.appendingPathComponent("Originals").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("Originals/one.jpg").path))
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("validation.txt")), Data("validation message".utf8))
    }

    func testAppStateSuppliesInjectedStager() throws {
        let suite = "ExportStage-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(false, forKey: "supabase_enabled")
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent(suite, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            userDefaults: defaults,
            sessionExportArtifactStager: FixedSessionExportArtifactStager(),
            environment: [:],
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        let result = try app.makeSessionExportArtifactStager().stage(
            request(source: root), progress: nil
        )
        XCTAssertEqual(result.root.path, "/injected/export")
        XCTAssertEqual(result.expectedPaths, ["injected.txt"])
        let gallery = try app.makeSessionExportArtifactStager().stageGallery(request(source: root))
        XCTAssertEqual(gallery.root.path, "/injected/gallery")
    }
}
