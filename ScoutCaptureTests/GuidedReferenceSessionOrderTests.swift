import XCTest
@testable import ScoutCapture

final class GuidedReferenceSessionOrderTests: XCTestCase {
    func testFinalizedPriorSessionsPrecedeNewerDraftsAndUseDeliveryDate() {
        let propertyID = UUID()
        let current = Session(propertyID: propertyID, startedAt: Date(timeIntervalSince1970: 500))
        let newerDraft = Session(propertyID: propertyID, startedAt: Date(timeIntervalSince1970: 400))
        let olderFinalized = Session(
            propertyID: propertyID, startedAt: Date(timeIntervalSince1970: 100),
            status: .completed, endedAt: Date(timeIntervalSince1970: 450)
        )
        let newerFinalized = Session(
            propertyID: propertyID, startedAt: Date(timeIntervalSince1970: 200),
            status: .completed, endedAt: Date(timeIntervalSince1970: 300)
        )

        let result = GuidedReferenceSessionOrder().priorSessions(
            currentSession: current, baselineSessionID: nil,
            orderedSessions: [newerDraft, newerFinalized, current, olderFinalized]
        )

        XCTAssertEqual(result.map(\.id), [olderFinalized.id, newerFinalized.id, newerDraft.id])
    }

    func testExcludesCurrentBaselineDeletedAndLaterSessions() {
        let propertyID = UUID()
        let current = Session(propertyID: propertyID, startedAt: Date(timeIntervalSince1970: 300))
        let baseline = Session(propertyID: propertyID, startedAt: Date(timeIntervalSince1970: 100))
        let deleted = Session(
            propertyID: propertyID, startedAt: Date(timeIntervalSince1970: 150),
            deletedAt: Date(timeIntervalSince1970: 250)
        )
        let later = Session(propertyID: propertyID, startedAt: Date(timeIntervalSince1970: 400))
        let prior = Session(propertyID: propertyID, startedAt: Date(timeIntervalSince1970: 200))
        let policy = GuidedReferenceSessionOrder()

        XCTAssertEqual(policy.priorSessions(
            currentSession: current, baselineSessionID: baseline.id,
            orderedSessions: [current, baseline, deleted, later, prior]
        ).map(\.id), [prior.id])
        XCTAssertTrue(policy.priorSessions(
            currentSession: nil, baselineSessionID: baseline.id,
            orderedSessions: [prior]
        ).isEmpty)
    }
}
