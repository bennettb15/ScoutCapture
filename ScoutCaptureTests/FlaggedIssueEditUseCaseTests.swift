import XCTest
@testable import ScoutCapture

private final class InMemoryFlaggedIssueEditStore: FlaggedIssueEditStoring {
    var observations: [Observation]
    var saved: [Observation] = []

    init(observations: [Observation]) { self.observations = observations }

    func loadObservations(propertyID: UUID) throws -> [Observation] { observations }

    func saveObservation(_ observation: Observation) throws -> Observation {
        saved.append(observation)
        return observation
    }
}

final class FlaggedIssueEditUseCaseTests: XCTestCase {
    func testReassignmentMovesLinkedPhotoAndKeepsOtherSourcePhoto() throws {
        let propertyID = UUID()
        let sessionID = UUID()
        let earlierShot = Shot()
        let movedShot = Shot()
        let targetShot = Shot()
        let source = Observation(
            propertyID: propertyID, linkedShotID: movedShot.id,
            shots: [earlierShot, movedShot]
        )
        let target = Observation(
            propertyID: propertyID, linkedShotID: targetShot.id,
            shots: [targetShot]
        )
        let store = InMemoryFlaggedIssueEditStore(observations: [source, target])

        XCTAssertTrue(try FlaggedIssueEditUseCase(store: store).reassignLinkedPhoto(
            propertyID: propertyID, sessionID: sessionID,
            sourceID: source.id, targetID: target.id
        ))
        XCTAssertEqual(store.saved.map(\.id), [target.id, source.id])
        XCTAssertEqual(store.saved[0].linkedShotID, movedShot.id)
        XCTAssertEqual(store.saved[0].shots.map(\.id), [targetShot.id, movedShot.id])
        XCTAssertEqual(store.saved[1].linkedShotID, earlierShot.id)
        XCTAssertEqual(store.saved[1].shots.map(\.id), [earlierShot.id, movedShot.id])
        XCTAssertEqual(store.saved[0].updatedInSessionID, sessionID)
        XCTAssertEqual(store.saved[1].updatedInSessionID, sessionID)
    }

    func testReassignmentWithoutLinkedPhotoDoesNotWrite() throws {
        let propertyID = UUID()
        let source = Observation(propertyID: propertyID)
        let target = Observation(propertyID: propertyID)
        let store = InMemoryFlaggedIssueEditStore(observations: [source, target])

        XCTAssertFalse(try FlaggedIssueEditUseCase(store: store).reassignLinkedPhoto(
            propertyID: propertyID, sessionID: UUID(),
            sourceID: source.id, targetID: target.id
        ))
        XCTAssertTrue(store.saved.isEmpty)
    }

    func testDetailLabelTrimsAndRecordsSession() throws {
        let propertyID = UUID()
        let sessionID = UUID()
        let issue = Observation(propertyID: propertyID, detailType: "Overview")
        let store = InMemoryFlaggedIssueEditStore(observations: [issue])

        XCTAssertTrue(try FlaggedIssueEditUseCase(store: store).updateDetailLabel(
            propertyID: propertyID, sessionID: sessionID,
            issueID: issue.id, detailLabel: " South Sidewalk "
        ))
        XCTAssertEqual(store.saved.first?.detailType, "South Sidewalk")
        XCTAssertEqual(store.saved.first?.updatedInSessionID, sessionID)
        XCTAssertFalse(try FlaggedIssueEditUseCase(store: store).updateDetailLabel(
            propertyID: propertyID, sessionID: sessionID,
            issueID: issue.id, detailLabel: "  "
        ))
        XCTAssertEqual(store.saved.count, 1)
    }

    func testRetakeRefreshesLinkedAndHistoricalPhotoCopies() throws {
        let propertyID = UUID()
        let shotID = UUID()
        let oldShot = Shot(id: shotID, note: "old")
        let retaken = Shot(id: shotID, note: "new")
        let linked = Observation(
            propertyID: propertyID, linkedShotID: shotID, shots: [oldShot]
        )
        let historical = Observation(propertyID: propertyID, shots: [oldShot])
        let missingHistory = Observation(propertyID: propertyID, linkedShotID: shotID)
        let unrelated = Observation(propertyID: propertyID)
        let store = InMemoryFlaggedIssueEditStore(observations: [
            linked, historical, missingHistory, unrelated
        ])

        XCTAssertTrue(try FlaggedIssueEditUseCase(store: store).refreshLinkedPhoto(
            retaken, propertyID: propertyID
        ))
        XCTAssertEqual(store.saved.map(\.id), [linked.id, historical.id, missingHistory.id])
        XCTAssertEqual(store.saved.map { $0.shots.first?.note }, ["new", "new", "new"])
    }

    func testRetakeWithoutMatchingIssueDoesNotWrite() throws {
        let propertyID = UUID()
        let store = InMemoryFlaggedIssueEditStore(observations: [
            Observation(propertyID: propertyID)
        ])

        XCTAssertFalse(try FlaggedIssueEditUseCase(store: store).refreshLinkedPhoto(
            Shot(), propertyID: propertyID
        ))
        XCTAssertTrue(store.saved.isEmpty)
    }
}
