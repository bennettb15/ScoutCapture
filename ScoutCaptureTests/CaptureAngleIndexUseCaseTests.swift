import XCTest
@testable import ScoutCapture

private struct InMemoryCaptureAngleReader: CaptureAngleMetadataReading {
    let sessions: [Session]
    let metadataBySessionID: [UUID: SessionMetadata]

    func cameraLocalSessions(propertyID: UUID) -> [Session] { sessions }

    func cameraSessionMetadata(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata {
        guard let metadata = metadataBySessionID[sessionID] else {
            throw NSError(domain: "InMemoryCaptureAngleReader", code: 1)
        }
        return metadata
    }
}

final class CaptureAngleIndexUseCaseTests: XCTestCase {
    private func shot(
        session: Session, angle: Int, elevation: String = "North",
        detail: String = "Overview"
    ) -> ShotMetadata {
        ShotMetadata(
            shotID: UUID(), propertyID: session.propertyID, sessionID: session.id,
            createdAt: Date(timeIntervalSince1970: 100),
            updatedAt: Date(timeIntervalSince1970: 100),
            building: " B1 ", elevation: elevation, detailType: detail,
            angleIndex: angle,
            shotKey: ShotMetadata.makeShotKey(
                building: "B1", elevation: elevation, detailType: detail, angleIndex: angle
            ),
            isGuided: false, isFlagged: false, issueID: nil, issueStatus: nil,
            noteText: nil, noteCategory: nil,
            originalFilename: "photo.jpg", originalRelativePath: "Originals/photo.jpg",
            originalByteSize: 10, stampedFilename: nil, stampedRelativePath: nil,
            captureMode: nil, lens: nil, exifOrientation: nil,
            latitude: nil, longitude: nil, accuracyMeters: nil,
            imageWidth: nil, imageHeight: nil
        )
    }

    private func metadata(session: Session, shots: [ShotMetadata]) -> SessionMetadata {
        SessionMetadata(
            schemaVersion: 12, propertyID: session.propertyID, sessionID: session.id,
            propertyNameAtCapture: "Test", propertyNameAtExport: nil,
            startedAt: session.startedAt, endedAt: nil,
            status: .draft, isBaselineSession: false, exportedAt: nil,
            appVersion: "2.0", deviceModel: "Test", osVersion: "Test",
            shots: shots, issues: []
        )
    }

    func testUsesFirstAvailableAngleAcrossSessionsAndExcludesRetakeShot() {
        let propertyID = UUID()
        let first = Session(propertyID: propertyID)
        let second = Session(propertyID: propertyID)
        let firstShot = shot(session: first, angle: 1)
        let retaken = shot(session: first, angle: 4)
        let otherLocation = shot(session: second, angle: 10, elevation: "South")
        let reader = InMemoryCaptureAngleReader(
            sessions: [first, second],
            metadataBySessionID: [
                first.id: metadata(session: first, shots: [firstShot, retaken]),
                second.id: metadata(session: second, shots: [otherLocation])
            ]
        )
        let useCase = CaptureAngleIndexUseCase(reader: reader)

        XCTAssertEqual(useCase.nextIndex(
            propertyID: propertyID, building: "b1", elevation: "north elevation",
            detailType: " overview ", excludingShotID: UUID()
        ), 2)
        XCTAssertEqual(useCase.nextIndex(
            propertyID: propertyID, building: "b1", elevation: "North",
            detailType: "Overview", excludingShotID: retaken.shotID
        ), 2)
    }

    func testReferenceAnglesClaimSlotsUntilReclassifiedOrSuperseded() {
        let propertyID = UUID()
        let referenceSession = Session(propertyID: propertyID)
        let currentSession = Session(propertyID: propertyID)
        let referenceOne = shot(session: referenceSession, angle: 1)
        let referenceTwo = shot(session: referenceSession, angle: 2)
        let currentOne = shot(session: currentSession, angle: 1)

        func nextIndex(referenceTwo: ShotMetadata) -> Int {
            let reader = InMemoryCaptureAngleReader(
                sessions: [referenceSession, currentSession],
                metadataBySessionID: [
                    referenceSession.id: metadata(session: referenceSession,
                        shots: [referenceOne, referenceTwo]),
                    currentSession.id: metadata(session: currentSession, shots: [currentOne])
                ]
            )
            return CaptureAngleIndexUseCase(reader: reader).nextIndex(
                propertyID: propertyID, building: "B1", elevation: "North",
                detailType: "Overview", excludingShotID: UUID()
            )
        }

        XCTAssertEqual(nextIndex(referenceTwo: referenceTwo), 3)
        var reclassifiedTwo = referenceTwo
        reclassifiedTwo.detailType = "Sidewalk"
        XCTAssertEqual(nextIndex(referenceTwo: reclassifiedTwo), 2)
        var supersededTwo = referenceTwo
        supersededTwo.lifecycleState = .superseded
        XCTAssertEqual(nextIndex(referenceTwo: supersededTwo), 2)
    }
}
