import XCTest
@testable import ScoutCapture

private final class InMemoryFlaggedFollowUpStore: FlaggedObservationFollowUpStoring {
    var calls: [String] = []
    var failObservationSave = false
    var failMetadataSync = false
    var syncedKind: String?
    var scheduledReason: String?

    func saveObservation(_ observation: Observation) throws -> Observation {
        calls.append("observation")
        if failObservationSave { throw NSError(domain: "FlaggedFollowUpTest", code: 1) }
        return observation
    }

    func syncSessionMetadata(
        propertyID: UUID, sessionID: UUID, observation: Observation,
        shotID: UUID?, trade: String?, activeCaptureKind: String,
        updatedAt: Date
    ) throws {
        calls.append("metadata")
        syncedKind = activeCaptureKind
        if failMetadataSync { throw NSError(domain: "FlaggedFollowUpTest", code: 2) }
    }

    func requestShotMetadataSync(
        propertyID: UUID, sessionID: UUID, shotID: UUID,
        reason: String
    ) {
        calls.append("remote")
        scheduledReason = reason
    }
}

final class FlaggedObservationFollowUpUseCaseTests: XCTestCase {
    func testFollowUpSavesObservationThenSyncsMetadataAndSchedulesRemoteWrite() throws {
        let propertyID = UUID()
        let store = InMemoryFlaggedFollowUpStore()
        let observation = Observation(propertyID: propertyID)

        let persisted = try FlaggedObservationFollowUpUseCase(store: store).persist(
            observation,
            propertyID: propertyID,
            sessionID: UUID(),
            shotID: UUID(),
            trade: "Masonry",
            isRetake: false,
            syncReason: "flagged_issue_updated"
        )

        XCTAssertEqual(persisted.id, observation.id)
        XCTAssertEqual(store.calls, ["observation", "metadata", "remote"])
        XCTAssertEqual(store.syncedKind, "follow_up_capture")
        XCTAssertEqual(store.scheduledReason, "flagged_issue_updated")
    }

    func testRetakeKeepsSavedObservationWhenMetadataSyncFails() throws {
        let propertyID = UUID()
        let store = InMemoryFlaggedFollowUpStore()
        store.failMetadataSync = true

        let persisted = try FlaggedObservationFollowUpUseCase(store: store).persist(
            Observation(propertyID: propertyID),
            propertyID: propertyID,
            sessionID: UUID(),
            shotID: UUID(),
            trade: "Masonry",
            isRetake: true,
            syncReason: "flagged_issue_updated"
        )

        XCTAssertEqual(persisted.propertyID, propertyID)
        XCTAssertEqual(store.syncedKind, "retake")
        XCTAssertEqual(store.calls, ["observation", "metadata"])
    }

    func testFailedObservationSaveStopsDependentWrites() {
        let propertyID = UUID()
        let store = InMemoryFlaggedFollowUpStore()
        store.failObservationSave = true

        XCTAssertThrowsError(try FlaggedObservationFollowUpUseCase(store: store).persist(
            Observation(propertyID: propertyID),
            propertyID: propertyID,
            sessionID: UUID(),
            shotID: UUID(),
            trade: "Masonry",
            isRetake: false,
            syncReason: "flagged_issue_updated"
        ))
        XCTAssertEqual(store.calls, ["observation"])
    }
}
