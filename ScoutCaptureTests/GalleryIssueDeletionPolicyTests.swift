import XCTest
@testable import ScoutCapture

final class GalleryIssueDeletionPolicyTests: XCTestCase {
    func testBaselineDeletionRemovesOnlyMatchingCurrentSessionIssue() {
        let propertyID = UUID()
        let sessionID = UUID()
        let deleted = Observation(propertyID: propertyID, sessionID: sessionID,
                                  shots: [Shot(imageLocalIdentifier: "deleted")])
        let prior = Observation(propertyID: propertyID, sessionID: UUID(),
                                shots: [Shot(imageLocalIdentifier: "deleted")])

        let result = GalleryIssueDeletionPolicy.updatedObservations(
            [deleted, prior], deletedImageIDs: ["deleted"], deletedShotIDs: [],
            isBaselineSession: true, currentSessionID: sessionID,
            baselineGuidedKeys: [], baselineFlaggedKeys: []
        )

        XCTAssertEqual(result?.observations.map(\.id), [prior.id])
        XCTAssertEqual(result?.deletedObservationIDs, [deleted.id])
    }

    func testLaterDeletionReopensExistingIssueAndRelinksRemainingPhoto() {
        let propertyID = UUID()
        let sessionID = UUID()
        let keptShot = Shot(imageLocalIdentifier: "kept")
        let removedShot = Shot(imageLocalIdentifier: "removed")
        let issue = Observation(
            propertyID: propertyID, sessionID: UUID(), status: .resolved,
            linkedShotID: removedShot.id, resolutionPhotoRef: "removed",
            resolutionStatement: "resolved", updatedInSessionID: sessionID,
            resolvedInSessionID: sessionID, building: "B1",
            targetElevation: "North", detailType: "Overview",
            shots: [keptShot, removedShot]
        )

        let result = GalleryIssueDeletionPolicy.updatedObservations(
            [issue], deletedImageIDs: ["removed"], deletedShotIDs: [],
            isBaselineSession: false, currentSessionID: sessionID,
            baselineGuidedKeys: [], baselineFlaggedKeys: ["b1|north|overview|1"]
        )

        XCTAssertEqual(result?.observations.count, 1)
        XCTAssertEqual(result?.observations.first?.shots.map(\.id), [keptShot.id])
        XCTAssertEqual(result?.observations.first?.linkedShotID, keptShot.id)
        XCTAssertEqual(result?.observations.first?.status, .active)
        XCTAssertNil(result?.observations.first?.resolutionPhotoRef)
        XCTAssertTrue(result?.deletedObservationIDs.isEmpty ?? false)
    }

    func testLaterDeletionRemovesNewIssueButKeepsResolutionRequiredStatus() {
        let propertyID = UUID()
        let sessionID = UUID()
        let newIssue = Observation(propertyID: propertyID, sessionID: sessionID,
                                   shots: [Shot(imageLocalIdentifier: "new")])
        let required = Observation(propertyID: propertyID, sessionID: UUID(),
                                   status: .resolutionRequired,
                                   shots: [Shot(imageLocalIdentifier: "required")])

        let result = GalleryIssueDeletionPolicy.updatedObservations(
            [newIssue, required], deletedImageIDs: ["new", "required"], deletedShotIDs: [],
            isBaselineSession: false, currentSessionID: sessionID,
            baselineGuidedKeys: [], baselineFlaggedKeys: []
        )

        XCTAssertEqual(result?.deletedObservationIDs, [newIssue.id])
        XCTAssertEqual(result?.observations.map(\.id), [required.id])
        XCTAssertEqual(result?.observations.first?.status, .resolutionRequired)
    }

    func testUnmatchedImageDoesNotRequestWrite() {
        let issue = Observation(propertyID: UUID(), shots: [Shot(imageLocalIdentifier: "kept")])
        XCTAssertNil(GalleryIssueDeletionPolicy.updatedObservations(
            [issue], deletedImageIDs: ["other"], deletedShotIDs: [],
            isBaselineSession: false, currentSessionID: UUID(),
            baselineGuidedKeys: [], baselineFlaggedKeys: []
        ))
    }
}
