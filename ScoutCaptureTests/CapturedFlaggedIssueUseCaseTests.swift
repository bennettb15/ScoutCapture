import XCTest
@testable import ScoutCapture

private final class InMemoryCapturedFlaggedIssueStore: CapturedFlaggedIssueStoring {
    var saved: [Observation] = []
    var shouldFail = false

    func saveCapturedFlaggedIssue(_ observation: Observation) throws -> Observation {
        if shouldFail { throw NSError(domain: "Test", code: 1) }
        saved.append(observation)
        return observation
    }
}

final class CapturedFlaggedIssueUseCaseTests: XCTestCase {
    func testCreatesExactlyOneLinkedIssue() throws {
        let store = InMemoryCapturedFlaggedIssueStore()
        let photo = Shot()
        let created = try CapturedFlaggedIssueUseCase(store: store).create(
            propertyID: UUID(), sessionID: UUID(), shot: photo,
            noteText: "Cracked masonry", normalizedPriority: "Medium",
            canonicalTrade: "Masonry", building: "B1",
            elevation: "North", detailType: "Overview"
        )

        XCTAssertEqual(store.saved.count, 1)
        XCTAssertEqual(created, store.saved.first)
        XCTAssertEqual(created?.linkedShotID, photo.id)
    }

    func testInvalidInputDoesNotWriteAndStorageFailurePropagates() throws {
        let store = InMemoryCapturedFlaggedIssueStore()
        let useCase = CapturedFlaggedIssueUseCase(store: store)
        let photo = Shot()
        let invalid = try useCase.create(
            propertyID: UUID(), sessionID: UUID(), shot: photo,
            noteText: "", normalizedPriority: "Medium",
            canonicalTrade: "Masonry", building: "B1",
            elevation: "North", detailType: "Overview"
        )
        XCTAssertNil(invalid)
        XCTAssertTrue(store.saved.isEmpty)

        store.shouldFail = true
        XCTAssertThrowsError(try useCase.create(
            propertyID: UUID(), sessionID: UUID(), shot: photo,
            noteText: "Cracked masonry", normalizedPriority: "Medium",
            canonicalTrade: "Masonry", building: "B1",
            elevation: "North", detailType: "Overview"
        ))
        XCTAssertTrue(store.saved.isEmpty)
    }
}
