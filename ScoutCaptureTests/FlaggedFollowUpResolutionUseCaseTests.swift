import XCTest
@testable import ScoutCapture

final class FlaggedFollowUpResolutionUseCaseTests: XCTestCase {
    func testReadsResolvesAndPersistsSelectedIssue() throws {
        let propertyID = UUID()
        let sessionID = UUID()
        let target = Observation(propertyID: propertyID, status: .active)
        let reader = ResolutionReader(observations: [target])
        let store = ResolutionStore()
        let shot = Shot(imageLocalIdentifier: "/photo.jpg")

        let outcome = try FlaggedFollowUpResolutionUseCase(reader: reader, store: store).execute(
            propertyID: propertyID, targetID: target.id,
            shot: shot, sessionID: sessionID,
            photoReference: nil, defaultPriority: "Medium",
            requiresReview: true, trade: "Masonry", isRetake: false
        )

        guard case .saved(let persisted) = outcome else {
            return XCTFail("Expected saved resolution")
        }
        XCTAssertEqual(reader.requestedPropertyID, propertyID)
        XCTAssertEqual(persisted.status, .pendingReview)
        XCTAssertEqual(persisted.linkedShotID, shot.id)
        XCTAssertEqual(store.saved?.id, target.id)
        XCTAssertEqual(store.syncReason, "flagged_issue_field_resolution")
        XCTAssertEqual(store.syncCaptureKind, "follow_up_capture")
    }

    func testMissingOrResolutionRequiredIssueDoesNotWrite() throws {
        let propertyID = UUID()
        let required = Observation(propertyID: propertyID, status: .resolutionRequired)
        let reader = ResolutionReader(observations: [required])
        let store = ResolutionStore()
        let useCase = FlaggedFollowUpResolutionUseCase(reader: reader, store: store)
        func execute(_ id: UUID) throws -> FlaggedFollowUpResolutionOutcome {
            try useCase.execute(
                propertyID: propertyID, targetID: id,
                shot: Shot(), sessionID: UUID(),
                photoReference: nil, defaultPriority: "Medium",
                requiresReview: false, trade: "Masonry", isRetake: false
            )
        }

        guard case .missing = try execute(UUID()) else { return XCTFail("Expected missing") }
        guard case .resolutionRequired = try execute(required.id) else {
            return XCTFail("Expected resolution-required")
        }
        XCTAssertNil(store.saved)
    }
}

private final class ResolutionReader: CapturedIssueObservationReading {
    let observations: [Observation]
    var requestedPropertyID: UUID?

    init(observations: [Observation]) { self.observations = observations }

    func cameraObservations(propertyID: UUID) throws -> [Observation] {
        requestedPropertyID = propertyID
        return observations
    }
}

private final class ResolutionStore: FlaggedObservationFollowUpStoring {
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
