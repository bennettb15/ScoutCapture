import XCTest
@testable import ScoutCapture

private final class RecordingFastRuntimeDraftReader: FastRuntimeDraftResumeReading, @unchecked Sendable {
    private(set) var loadedURLs: [URL] = []

    func resolve(summary: FastRuntimeSavedDraftSummary, stableRoot: URL?) -> FastRuntimeResolvedDraft {
        FastRuntimeResolvedDraft(
            summary: summary,
            storageRoot: URL(fileURLWithPath: summary.draftRootPath),
            metadataURL: URL(fileURLWithPath: summary.metadataPath),
            didRelocate: false
        )
    }

    func exists(at url: URL) -> Bool { false }

    func loadShots(at metadataURL: URL) -> [FastRuntimeShotRecord] {
        loadedURLs.append(metadataURL)
        return []
    }
}

final class FastRuntimeDraftResumeReaderTests: XCTestCase {
    @MainActor
    func testAppStateSuppliesInjectedDraftReaderToCamera() {
        let reader = RecordingFastRuntimeDraftReader()
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("InjectedDraftReader-\(UUID().uuidString)", isDirectory: true)
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            fastRuntimeDraftResumeReader: reader,
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }
        let metadataURL = root.appendingPathComponent("Metadata/fast-lane-shots.json")

        XCTAssertTrue(app.makeFastRuntimeDraftResumeReader().loadShots(at: metadataURL).isEmpty)
        XCTAssertEqual(reader.loadedURLs, [metadataURL])
    }

    func testRelocatedDraftUsesStableFolderAndKeepsSummaryIdentity() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("FastDraftResume-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let stableRoot = root.appendingPathComponent("stable", isDirectory: true)
        let metadataURL = stableRoot.appendingPathComponent("Metadata/fast-lane-shots.json")
        try FileManager.default.createDirectory(at: metadataURL.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try Data("[]".utf8).write(to: metadataURL)
        let sessionID = UUID()
        let summary = FastRuntimeSavedDraftSummary(
            propertyID: UUID(), sessionID: sessionID, orgID: UUID(),
            sessionType: .fullDocumentation, fullDocumentationMode: .completeCapture,
            ownerUserID: nil, ownerEmail: nil, ownerDeviceID: "device-test",
            createdAt: Date(timeIntervalSinceReferenceDate: 100),
            updatedAt: Date(timeIntervalSinceReferenceDate: 200), photoCount: 1,
            lastLocationMode: "exterior", lastMetadataContext: nil,
            draftRootPath: root.appendingPathComponent("missing").path,
            metadataPath: root.appendingPathComponent("missing/Metadata/fast-lane-shots.json").path
        )
        let reader = FileFastRuntimeDraftResumeReader()
        let resolved = reader.resolve(summary: summary, stableRoot: stableRoot)
        XCTAssertTrue(resolved.didRelocate)
        XCTAssertEqual(resolved.summary.sessionID, sessionID)
        XCTAssertEqual(resolved.summary.draftRootPath, stableRoot.path)
        XCTAssertEqual(resolved.metadataURL, metadataURL)
        XCTAssertTrue(reader.exists(at: resolved.storageRoot))
        XCTAssertTrue(reader.loadShots(at: resolved.metadataURL).isEmpty)

        let missing = reader.resolve(summary: summary, stableRoot: root.appendingPathComponent("also-missing"))
        XCTAssertFalse(missing.didRelocate)
        XCTAssertEqual(missing.summary, summary)
    }
}
