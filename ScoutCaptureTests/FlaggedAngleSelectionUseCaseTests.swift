import XCTest
@testable import ScoutCapture

private final class InMemoryFlaggedAngleReader: FlaggedAngleMetadataReading {
    var sessions: [Session] = []
    var metadataByID: [UUID: SessionMetadata] = [:]
    var readIDs: [UUID] = []

    func cameraLocalSessions(propertyID: UUID) -> [Session] { sessions }

    func cameraSessionMetadata(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata {
        readIDs.append(sessionID)
        guard let metadata = metadataByID[sessionID] else {
            throw NSError(domain: "InMemoryFlaggedAngleReader", code: 1)
        }
        return metadata
    }
}

final class FlaggedAngleSelectionUseCaseTests: XCTestCase {
    private func metadata(propertyID: UUID, sessionID: UUID, angle: Int) -> SessionMetadata {
        let shot = ShotMetadata(
            shotID: UUID(), propertyID: propertyID, sessionID: sessionID,
            createdAt: Date(timeIntervalSince1970: 100),
            updatedAt: Date(timeIntervalSince1970: 100),
            building: "B1", elevation: "North", detailType: "Overview", angleIndex: angle,
            shotKey: ShotMetadata.makeShotKey(
                building: "B1", elevation: "North", detailType: "Overview", angleIndex: angle
            ),
            isGuided: false, isFlagged: true, issueID: nil, issueStatus: "active",
            noteText: nil, noteCategory: nil,
            originalFilename: "photo.jpg", originalRelativePath: "Originals/photo.jpg",
            originalByteSize: 10, stampedFilename: nil, stampedRelativePath: nil,
            captureMode: nil, lens: nil, exifOrientation: nil,
            latitude: nil, longitude: nil, accuracyMeters: nil,
            imageWidth: nil, imageHeight: nil
        )
        return SessionMetadata(
            schemaVersion: 12, propertyID: propertyID, sessionID: sessionID,
            propertyNameAtCapture: "Test", propertyNameAtExport: nil,
            startedAt: Date(timeIntervalSince1970: 100), endedAt: nil,
            status: .draft, isBaselineSession: false, exportedAt: nil,
            appVersion: "2.0", deviceModel: "Test", osVersion: "Test",
            shots: [shot], issues: []
        )
    }

    func testCurrentSessionIsReadEvenBeforeItAppearsInLocalCatalog() {
        let propertyID = UUID()
        let currentID = UUID()
        let prior = Session(propertyID: propertyID)
        let reader = InMemoryFlaggedAngleReader()
        reader.sessions = [prior]
        reader.metadataByID = [
            currentID: metadata(propertyID: propertyID, sessionID: currentID, angle: 1),
            prior.id: metadata(propertyID: propertyID, sessionID: prior.id, angle: 2)
        ]

        let angle = FlaggedAngleSelectionUseCase(reader: reader).nextAvailableAngle(
            propertyID: propertyID, currentSessionID: currentID,
            building: "B1", elevation: "North", detailType: "Overview",
            excludingShotID: nil
        )

        XCTAssertEqual(angle, 3)
        XCTAssertEqual(reader.readIDs, [currentID, prior.id])
    }
}
