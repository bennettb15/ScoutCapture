import XCTest
@testable import ScoutCapture

final class GalleryLinkedRecordCleanupUseCaseTests: XCTestCase {
    func testDeletesMatchingBaselineIssueAndGuidedRowThroughStore() {
        let propertyID = UUID()
        let sessionID = UUID()
        let issue = Observation(propertyID: propertyID, sessionID: sessionID,
                                shots: [Shot(imageLocalIdentifier: "deleted")])
        let row = GuidedShot(title: "Photo", shot: Shot(imageLocalIdentifier: "deleted"))
        let store = CleanupStore(guided: [row], observations: [issue])

        GalleryLinkedRecordCleanupUseCase(store: store).cleanup(
            propertyID: propertyID, localIdentifiers: [" deleted "],
            isBaselineSession: true, currentSessionID: sessionID,
            baselineSessionID: nil
        )

        XCTAssertEqual(store.savedGuided?.count, 0)
        XCTAssertEqual(store.deletedIssueIDs, [issue.id])
        XCTAssertTrue(store.savedIssues.isEmpty)
        XCTAssertEqual(store.guidedPropertyIDs, [propertyID])
        XCTAssertEqual(store.issuePropertyIDs, [propertyID])
    }

    func testEmptyIdentifiersSkipAllStoreWork() {
        let store = CleanupStore(guided: [], observations: [])
        GalleryLinkedRecordCleanupUseCase(store: store).cleanup(
            propertyID: UUID(), localIdentifiers: [" ", ""],
            isBaselineSession: true, currentSessionID: nil,
            baselineSessionID: nil
        )
        XCTAssertTrue(store.guidedPropertyIDs.isEmpty)
        XCTAssertTrue(store.issuePropertyIDs.isEmpty)
        XCTAssertNil(store.savedGuided)
    }
}

private final class CleanupStore: GalleryLinkedRecordStore {
    let guided: [GuidedShot]
    let observations: [Observation]
    var guidedPropertyIDs: [UUID] = []
    var issuePropertyIDs: [UUID] = []
    var savedGuided: [GuidedShot]?
    var deletedIssueIDs: [UUID] = []
    var savedIssues: [Observation] = []

    init(guided: [GuidedShot], observations: [Observation]) {
        self.guided = guided
        self.observations = observations
    }

    func cameraLocalSessions(propertyID: UUID) -> [Session] { [] }

    func cameraGuidedShots(propertyID: UUID) throws -> [GuidedShot] {
        guidedPropertyIDs.append(propertyID)
        return guided
    }

    func cameraObservations(propertyID: UUID) throws -> [Observation] {
        issuePropertyIDs.append(propertyID)
        return observations
    }

    func cameraSaveGuidedShots(_ shots: [GuidedShot], propertyID: UUID) throws {
        savedGuided = shots
    }

    func galleryDeleteObservation(id: UUID, propertyID: UUID) throws {
        deletedIssueIDs.append(id)
    }

    func galleryUpdateObservation(_ observation: Observation) throws -> Observation {
        savedIssues.append(observation)
        return observation
    }
}
