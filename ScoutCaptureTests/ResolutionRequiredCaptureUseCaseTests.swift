import XCTest
@testable import ScoutCapture

final class ResolutionRequiredCaptureUseCaseTests: XCTestCase {
    func testConfirmsAndPersistsResolutionRequiredPhoto() throws {
        let propertyID = UUID()
        let sessionID = UUID()
        let issue = Observation(propertyID: propertyID, status: .resolutionRequired)
        let shot = Shot(imageLocalIdentifier: "/photo.jpg")
        let reader = ConfirmationReader(observations: [issue])
        let store = ConfirmationStore()

        let persisted = try ResolutionRequiredCaptureUseCase(reader: reader, store: store).confirm(
            propertyID: propertyID, issueID: issue.id,
            shot: shot, sessionID: sessionID,
            photoReference: "/photo.jpg", trade: "Masonry"
        )

        XCTAssertEqual(reader.requestedPropertyID, propertyID)
        XCTAssertEqual(persisted?.status, .resolved)
        XCTAssertEqual(persisted?.linkedShotID, shot.id)
        XCTAssertEqual(store.saved?.id, issue.id)
        XCTAssertEqual(store.syncCaptureKind, "follow_up_capture")
        XCTAssertEqual(store.syncReason, "flagged_issue_resolved")
    }

    func testMissingIssueDoesNotWrite() throws {
        let reader = ConfirmationReader(observations: [])
        let store = ConfirmationStore()

        let result = try ResolutionRequiredCaptureUseCase(reader: reader, store: store).confirm(
            propertyID: UUID(), issueID: UUID(),
            shot: Shot(), sessionID: UUID(),
            photoReference: nil, trade: ""
        )

        XCTAssertNil(result)
        XCTAssertNil(store.saved)
    }
}

private final class ConfirmationReader: CapturedIssueObservationReading {
    let observations: [Observation]
    var requestedPropertyID: UUID?

    init(observations: [Observation]) { self.observations = observations }

    func cameraObservations(propertyID: UUID) throws -> [Observation] {
        requestedPropertyID = propertyID
        return observations
    }
}

private final class ConfirmationStore: FlaggedObservationFollowUpStoring {
    var saved: Observation?
    var syncCaptureKind: String?
    var syncReason: String?

    func saveObservation(_ observation: Observation) throws -> Observation {
        saved = observation
        return observation
    }

    func syncSessionMetadata(
        propertyID: UUID, sessionID: UUID, observation: Observation,
        shotID: UUID?, trade: String?, activeCaptureKind: String,
        updatedAt: Date
    ) throws {
        syncCaptureKind = activeCaptureKind
    }

    func requestShotMetadataSync(
        propertyID: UUID, sessionID: UUID, shotID: UUID,
        reason: String
    ) {
        syncReason = reason
    }
}
