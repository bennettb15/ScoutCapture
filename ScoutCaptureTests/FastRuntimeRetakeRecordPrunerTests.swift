import XCTest
@testable import ScoutCapture

private final class RecordingRetakePruner: FastRuntimeRetakeRecordPruning, @unchecked Sendable {
    private(set) var requests: [FastRuntimeIssueRetakePruneRequest] = []
    private(set) var guidedRequests: [FastRuntimeGuidedRetakePruneRequest] = []

    func pruneIssue(_ request: FastRuntimeIssueRetakePruneRequest) -> Bool {
        requests.append(request)
        return true
    }

    func pruneGuided(_ request: FastRuntimeGuidedRetakePruneRequest) -> Bool {
        guidedRequests.append(request)
        return true
    }
}

@MainActor
final class FastRuntimeRetakeRecordPrunerTests: XCTestCase {
    func testLocalIssuePrunerKeepsReplacementAndUnrelatedShot() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("IssueRetakePrune-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let metadataURL = root.appendingPathComponent("fast-lane-shots.json")
        let propertyID = UUID()
        let sessionID = UUID()
        let issueID = UUID()
        func record(id: UUID, issue: UUID?) -> FastRuntimeShotRecord {
            FastRuntimeShotRecord(
                id: id, sessionID: sessionID, propertyID: propertyID, orgID: UUID(),
                sessionType: .fullDocumentation, capturedAt: Date(timeIntervalSince1970: 100),
                localFilePath: "/photo.jpg", originalRelativePath: "Originals/photo.jpg",
                captureKind: "flagged", firstCaptureKind: "flagged", captureLocationMode: "Exterior",
                metadataContext: FastRuntimeCaptureMetadata(
                    locationMode: "Exterior", building: "B1", elevation: "North",
                    detailType: "Overview", isFlagged: true, issueID: issue
                )
            )
        }
        let old = record(id: UUID(), issue: issueID)
        let replacement = record(id: UUID(), issue: issueID)
        let unrelated = record(id: UUID(), issue: UUID())
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode([old, replacement, unrelated]).write(to: metadataURL)

        XCTAssertTrue(LocalFastRuntimeRetakeRecordPruner().pruneIssue(FastRuntimeIssueRetakePruneRequest(
            metadataURL: metadataURL, propertyID: propertyID, sessionID: sessionID,
            issueID: issueID, keepingShotID: replacement.id
        )))

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let saved = try decoder.decode([FastRuntimeShotRecord].self, from: Data(contentsOf: metadataURL))
        XCTAssertEqual(saved.map(\.id), [replacement.id, unrelated.id])
    }

    func testAppStateSuppliesInjectedPruner() {
        let pruner = RecordingRetakePruner()
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("InjectedRetakePruner-\(UUID().uuidString)", isDirectory: true)
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            fastRuntimeRetakeRecordPruner: pruner,
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }
        let request = FastRuntimeIssueRetakePruneRequest(
            metadataURL: root.appendingPathComponent("fast-lane-shots.json"),
            propertyID: UUID(), sessionID: UUID(), issueID: UUID(), keepingShotID: UUID()
        )

        XCTAssertTrue(app.makeFastRuntimeRetakeRecordPruner().pruneIssue(request))
        XCTAssertEqual(pruner.requests.map(\.keepingShotID), [request.keepingShotID])
    }

    func testLocalGuidedPrunerKeepsReplacementAndUnrelatedShots() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("GuidedRetakePrune-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let metadataURL = root.appendingPathComponent("fast-lane-shots.json")
        let propertyID = UUID()
        let sessionID = UUID()
        func record(id: UUID, angle: Int, issueID: UUID? = nil) -> FastRuntimeShotRecord {
            FastRuntimeShotRecord(
                id: id, sessionID: sessionID, propertyID: propertyID, orgID: UUID(),
                sessionType: .fullDocumentation, capturedAt: Date(timeIntervalSince1970: 100),
                localFilePath: "/photo.jpg", originalRelativePath: "Originals/photo.jpg",
                captureKind: "guided", firstCaptureKind: "guided", captureLocationMode: "Exterior",
                metadataContext: FastRuntimeCaptureMetadata(
                    locationMode: "Exterior", building: "B1", elevation: "North",
                    detailType: "Overview", angleIndex: angle, isGuided: true, issueID: issueID
                )
            )
        }
        let old = record(id: UUID(), angle: 1)
        let replacement = record(id: UUID(), angle: 1)
        let anotherAngle = record(id: UUID(), angle: 2)
        let flagged = record(id: UUID(), angle: 1, issueID: UUID())
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode([old, replacement, anotherAngle, flagged]).write(to: metadataURL)

        XCTAssertTrue(LocalFastRuntimeRetakeRecordPruner().pruneGuided(FastRuntimeGuidedRetakePruneRequest(
            metadataURL: metadataURL, propertyID: propertyID, sessionID: sessionID,
            keepingShotID: replacement.id, building: "B1", elevation: "North",
            detailType: "Overview", angleIndex: 1
        )))

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let saved = try decoder.decode([FastRuntimeShotRecord].self, from: Data(contentsOf: metadataURL))
        XCTAssertEqual(saved.map(\.id), [replacement.id, anotherAngle.id, flagged.id])
    }

    func testGuidedRetakeDeletesRejectedOriginalButKeepsReplacement() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("GuidedRetakeFiles-\(UUID().uuidString)", isDirectory: true)
        let originals = root.appendingPathComponent("Originals", isDirectory: true)
        let metadata = root.appendingPathComponent("Metadata", isDirectory: true)
        let durable = root.appendingPathComponent("Durable/Originals", isDirectory: true)
        try FileManager.default.createDirectory(at: originals, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: metadata, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: durable, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let propertyID = UUID()
        let sessionID = UUID()
        let oldID = UUID()
        let newID = UUID()
        func shot(_ id: UUID) -> FastRuntimeShotRecord {
            FastRuntimeShotRecord(
                id: id, sessionID: sessionID, propertyID: propertyID, orgID: UUID(),
                sessionType: .fullDocumentation, capturedAt: Date(timeIntervalSince1970: 100),
                localFilePath: originals.appendingPathComponent("\(id).jpg").path,
                originalRelativePath: "Originals/\(id).jpg",
                captureKind: "guided", firstCaptureKind: "guided", captureLocationMode: "Exterior",
                metadataContext: FastRuntimeCaptureMetadata(
                    locationMode: "Exterior", building: "B1", elevation: "North",
                    detailType: "Overview", angleIndex: 1, isGuided: true
                )
            )
        }
        let metadataURL = metadata.appendingPathComponent("fast-lane-shots.json")
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode([shot(oldID), shot(newID)]).write(to: metadataURL)
        try Data([1]).write(to: originals.appendingPathComponent("\(oldID).jpg"))
        try Data([2]).write(to: originals.appendingPathComponent("\(newID).jpg"))
        try Data([1]).write(to: durable.appendingPathComponent("\(oldID).jpg"))
        try Data([2]).write(to: durable.appendingPathComponent("\(newID).jpg"))

        XCTAssertTrue(LocalFastRuntimeRetakeRecordPruner().pruneGuided(
            FastRuntimeGuidedRetakePruneRequest(
                metadataURL: metadataURL, propertyID: propertyID, sessionID: sessionID,
                keepingShotID: newID, building: "B1", elevation: "North",
                detailType: "Overview", angleIndex: 1,
                durableOriginalsDirectory: durable
            )
        ))
        XCTAssertFalse(FileManager.default.fileExists(atPath: originals.appendingPathComponent("\(oldID).jpg").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: originals.appendingPathComponent("\(newID).jpg").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: durable.appendingPathComponent("\(oldID).jpg").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: durable.appendingPathComponent("\(newID).jpg").path))
    }
}
