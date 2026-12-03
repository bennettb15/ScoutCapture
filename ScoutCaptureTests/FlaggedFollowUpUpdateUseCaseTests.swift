import XCTest
@testable import ScoutCapture

final class FlaggedFollowUpUpdateUseCaseTests: XCTestCase {
    func testReadsUpdatesAndPersistsSelectedIssue() throws {
        let propertyID = UUID()
        let sessionID = UUID()
        let target = Observation(propertyID: propertyID, status: .active)
        let other = Observation(propertyID: propertyID, status: .active)
        let shot = Shot(imageLocalIdentifier: "/follow-up.jpg")
        let reader = Reader(observations: [other, target])
        let store = Store()

        let outcome = try FlaggedFollowUpUpdateUseCase(reader: reader, store: store).execute(
            propertyID: propertyID, targetID: target.id,
            shot: shot, sessionID: sessionID,
            building: "B1", elevation: "North", detailType: "Overview",
            defaultPriority: "Medium", trade: "Masonry", isRetake: false
        )

        guard case .saved(let updated) = outcome else {
            return XCTFail("Expected saved update")
        }
        XCTAssertEqual(reader.requestedPropertyID, propertyID)
        XCTAssertEqual(updated.id, target.id)
        XCTAssertEqual(updated.linkedShotID, shot.id)
        XCTAssertEqual(store.saved?.id, target.id)
        XCTAssertEqual(store.syncCaptureKind, "follow_up_capture")
        XCTAssertEqual(store.syncReason, "flagged_issue_updated")
    }

    func testMissingOrResolutionRequiredIssueDoesNotWrite() throws {
        let propertyID = UUID()
        let required = Observation(propertyID: propertyID, status: .resolutionRequired)
        let reader = Reader(observations: [required])
        let store = Store()
        let useCase = FlaggedFollowUpUpdateUseCase(reader: reader, store: store)
        func execute(_ id: UUID) throws -> FlaggedFollowUpUpdateOutcome {
            try useCase.execute(
                propertyID: propertyID, targetID: id,
                shot: Shot(), sessionID: UUID(),
                building: "B1", elevation: "North", detailType: "Overview",
                defaultPriority: "Medium", trade: "Masonry", isRetake: false
            )
        }

        guard case .missing = try execute(UUID()) else { return XCTFail("Expected missing") }
        guard case .resolutionRequired = try execute(required.id) else {
            return XCTFail("Expected resolution-required")
        }
        XCTAssertNil(store.saved)
    }
}

private final class Reader: CapturedIssueObservationReading {
    let observations: [Observation]
    var requestedPropertyID: UUID?

    init(observations: [Observation]) { self.observations = observations }

    func cameraObservations(propertyID: UUID) throws -> [Observation] {
        requestedPropertyID = propertyID
        return observations
    }
}

private final class Store: FlaggedObservationFollowUpStoring {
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
