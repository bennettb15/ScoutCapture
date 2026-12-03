import XCTest
@testable import ScoutCapture

private final class RecordingIssueShotUpdater: FastRuntimeIssueShotUpdating {
    private(set) var updatedShotIDs: [UUID] = []

    func update(_ request: FastRuntimeIssueShotUpdate) -> Bool {
        updatedShotIDs.append(request.shotID)
        return true
    }
}

@MainActor
final class FastRuntimeIssueShotUpdaterTests: XCTestCase {
    func testLocalUpdaterChangesOnlyMatchingIssueRecord() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("IssueShotUpdate-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let metadataURL = root.appendingPathComponent("fast-lane-shots.json")
        let propertyID = UUID()
        let sessionID = UUID()
        let issueID = UUID()
        let target = FastRuntimeShotRecord(
            id: UUID(), sessionID: sessionID, propertyID: propertyID, orgID: UUID(),
            sessionType: .fullDocumentation, capturedAt: Date(timeIntervalSince1970: 100),
            localFilePath: "/photo.jpg", originalRelativePath: "Originals/photo.jpg",
            captureKind: "flagged", firstCaptureKind: "flagged", captureLocationMode: "Exterior",
            metadataContext: nil
        )
        let other = FastRuntimeShotRecord(
            id: UUID(), sessionID: UUID(), propertyID: propertyID, orgID: UUID(),
            sessionType: .fullDocumentation, capturedAt: Date(timeIntervalSince1970: 200),
            localFilePath: "/other.jpg", originalRelativePath: "Originals/other.jpg",
            captureKind: "ordinary", firstCaptureKind: "ordinary", captureLocationMode: "Exterior",
            metadataContext: nil
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode([target, other]).write(to: metadataURL)

        XCTAssertTrue(LocalFastRuntimeIssueShotUpdater().update(FastRuntimeIssueShotUpdate(
            metadataURL: metadataURL, propertyID: propertyID, sessionID: sessionID,
            shotID: target.id, issueID: issueID, captureKind: "follow_up",
            reason: "Updated reason", priority: "Medium", trade: "Masonry", issueStatus: "active"
        )))

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let saved = try decoder.decode([FastRuntimeShotRecord].self, from: Data(contentsOf: metadataURL))
        XCTAssertEqual(saved.count, 2)
        XCTAssertEqual(saved[0].captureKind, "follow_up")
        XCTAssertEqual(saved[0].metadataContext?.issueID, issueID)
        XCTAssertEqual(saved[0].metadataContext?.detailNote, "Updated reason")
        XCTAssertEqual(saved[0].metadataContext?.priority, "Medium")
        XCTAssertEqual(saved[0].metadataContext?.trade, "Masonry")
        XCTAssertEqual(saved[1], other)
    }

    func testAppStateSuppliesInjectedUpdater() {
        let updater = RecordingIssueShotUpdater()
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("InjectedIssueUpdater-\(UUID().uuidString)", isDirectory: true)
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            fastRuntimeIssueShotUpdater: updater,
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }
        let shotID = UUID()

        app.makeFastRuntimeIssueShotUpdater().update(FastRuntimeIssueShotUpdate(
            metadataURL: root.appendingPathComponent("fast-lane-shots.json"),
            propertyID: UUID(), sessionID: UUID(), shotID: shotID, issueID: UUID(),
            captureKind: "follow_up", reason: nil, priority: "", trade: nil, issueStatus: nil
        ))

        XCTAssertEqual(updater.updatedShotIDs, [shotID])
    }
}
