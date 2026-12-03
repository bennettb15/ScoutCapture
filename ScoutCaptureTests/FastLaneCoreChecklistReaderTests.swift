import Foundation
import XCTest
@testable import ScoutCapture

private struct StubChecklistDraftReader: FastRuntimeDraftResumeReading, @unchecked Sendable {
    let shots: [FastRuntimeShotRecord]

    func resolve(summary: FastRuntimeSavedDraftSummary, stableRoot: URL?) -> FastRuntimeResolvedDraft {
        fatalError("Core checklist does not resolve a draft")
    }
    func exists(at url: URL) -> Bool { false }
    func loadShots(at metadataURL: URL) -> [FastRuntimeShotRecord] { shots }
}

final class FastLaneCoreChecklistReaderTests: XCTestCase {
    func testReadsOnlyExistingShotsForCurrentPropertyAndSession() {
        let propertyID = UUID()
        let sessionID = UUID()
        let metadata = FastRuntimeCaptureMetadata(
            building: "B1", elevation: "North", detailType: "Overview", angleIndex: 1
        )
        func shot(_ id: UUID = UUID(), property: UUID = propertyID,
                  session: UUID = sessionID, path: String,
                  context: FastRuntimeCaptureMetadata? = metadata) -> FastRuntimeShotRecord {
            FastRuntimeShotRecord(
                id: id, sessionID: session, propertyID: property, orgID: nil,
                sessionType: .fullDocumentation, capturedAt: Date(timeIntervalSince1970: 1),
                localFilePath: "", originalRelativePath: path,
                captureKind: "ordinary", firstCaptureKind: "ordinary",
                captureLocationMode: "Exterior", metadataContext: context
            )
        }
        let reader = FastLaneCoreChecklistReader(
            draftReader: StubChecklistDraftReader(shots: [
                shot(path: "Originals/kept.jpg"),
                shot(path: "Originals/missing.jpg"),
                shot(property: UUID(), path: "Originals/other-property.jpg"),
                shot(session: UUID(), path: "Originals/other-session.jpg"),
                shot(path: "Originals/no-metadata.jpg", context: nil)
            ]),
            fileExists: { $0.hasSuffix("/Originals/kept.jpg") }
        )
        let rows = reader.rows(
            metadataURL: URL(fileURLWithPath: "/draft/Metadata/fast-lane-shots.json"),
            storageRoot: URL(fileURLWithPath: "/draft"),
            propertyID: propertyID, sessionID: sessionID,
            building: "B1", elevation: "North"
        )
        XCTAssertEqual(rows.first(where: { $0.id == "overview" })?.photoCount, 1)
        XCTAssertEqual(rows.first(where: { $0.id == "overview" })?.angleCount, 1)
        XCTAssertEqual(rows.first(where: { $0.id == "elevation" })?.photoCount, 0)
    }
}
