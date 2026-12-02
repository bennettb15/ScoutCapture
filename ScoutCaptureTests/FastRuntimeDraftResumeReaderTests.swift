import XCTest
@testable import ScoutCapture

final class FastRuntimeDraftResumeReaderTests: XCTestCase {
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
