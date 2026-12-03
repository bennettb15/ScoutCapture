import XCTest
@testable import ScoutCapture

final class PersistedGuidedSummaryUseCaseTests: XCTestCase {
    func testMetadataCountsOnlyMaterialPhotoAndMatchingGuidedRow() {
        let propertyID = UUID()
        let session = Session(propertyID: propertyID)
        let row = GuidedShot(title: "B1 N Overview", building: "B1",
                             targetElevation: "North", detailType: "Overview", angleIndex: 1)
        let shot = ShotMetadata(
            shotID: UUID(), propertyID: propertyID, sessionID: session.id,
            createdAt: Date(timeIntervalSince1970: 100),
            updatedAt: Date(timeIntervalSince1970: 100),
            building: "B1", elevation: "North", detailType: "Overview", angleIndex: 1,
            shotKey: ShotMetadata.makeShotKey(
                building: "B1", elevation: "North", detailType: "Overview", angleIndex: 1
            ),
            isGuided: true, isFlagged: false, issueID: nil, issueStatus: nil,
            noteText: nil, noteCategory: nil,
            originalFilename: "photo.jpg", originalRelativePath: "Originals/photo.jpg",
            originalByteSize: 10, stampedFilename: nil, stampedRelativePath: nil,
            captureMode: nil, lens: nil, exifOrientation: nil,
            latitude: nil, longitude: nil, accuracyMeters: nil,
            imageWidth: nil, imageHeight: nil
        )
        let metadata = SessionMetadata(
            schemaVersion: 12, propertyID: propertyID, sessionID: session.id,
            propertyNameAtCapture: "Test", propertyNameAtExport: nil,
            startedAt: session.startedAt, endedAt: nil, status: .draft,
            isBaselineSession: false, exportedAt: nil,
            appVersion: "2.0", deviceModel: "Test", osVersion: "Test",
            shots: [shot], issues: []
        )
        let reader = SummaryReader(metadata: metadata, rows: [row], fileAvailable: true)
        let useCase = PersistedGuidedSummaryUseCase(reader: reader)

        let complete = useCase.summary(
            propertyID: propertyID, sessionID: session.id,
            visibleRows: { $0 }, isSkipped: { _ in false },
            isCapturedInCurrentSession: { _ in false }
        )
        XCTAssertEqual(complete.remaining, 0)
        XCTAssertEqual(complete.metadataShotCount, 1)

        reader.fileAvailable = false
        let missing = useCase.summary(
            propertyID: propertyID, sessionID: session.id,
            visibleRows: { $0 }, isSkipped: { _ in false },
            isCapturedInCurrentSession: { _ in false }
        )
        XCTAssertEqual(missing.remaining, 1)
        XCTAssertEqual(missing.metadataShotCount, 0)
    }

    func testFallbackCountsOnlyVisibleUncapturedUnskippedRows() {
        let propertyID = UUID()
        let sessionID = UUID()
        let rows = [GuidedShot(title: "Pending"), GuidedShot(title: "Hidden")]
        let reader = SummaryReader(metadata: nil, rows: rows, fileAvailable: false)

        let result = PersistedGuidedSummaryUseCase(reader: reader).summary(
            propertyID: propertyID, sessionID: sessionID,
            visibleRows: { Array($0.prefix(1)) },
            isSkipped: { _ in false },
            isCapturedInCurrentSession: { _ in false }
        )
        XCTAssertEqual(result.remaining, 1)
        XCTAssertEqual(result.metadataShotCount, 0)
        XCTAssertEqual(reader.requestedPropertyIDs, [propertyID])
    }
}

private final class SummaryReader: PersistedGuidedSummaryReading {
    let metadata: SessionMetadata?
    let rows: [GuidedShot]
    var fileAvailable: Bool
    var requestedPropertyIDs: [UUID] = []

    init(metadata: SessionMetadata?, rows: [GuidedShot], fileAvailable: Bool) {
        self.metadata = metadata
        self.rows = rows
        self.fileAvailable = fileAvailable
    }

    func cameraSessionMetadata(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata {
        guard let metadata else { throw NSError(domain: "Missing", code: 1) }
        return metadata
    }

    func cameraGuidedShots(propertyID: UUID) throws -> [GuidedShot] {
        requestedPropertyIDs.append(propertyID)
        return rows
    }

    func cameraSessionRelativeFileURL(
        propertyID: UUID, sessionID: UUID, relativePath: String
    ) -> URL? {
        fileAvailable ? URL(fileURLWithPath: "/photo.jpg") : nil
    }
}
