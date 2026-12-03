import XCTest
@testable import ScoutCapture

final class ActiveIssueListPolicyTests: XCTestCase {
    func testSeparatesActiveResolutionRequiredAndCurrentSessionResolvedRows() {
        let propertyID = UUID()
        let currentID = UUID()
        let old = Observation(
            propertyID: propertyID, createdAt: Date(timeIntervalSince1970: 100),
            statement: "Old", status: .active
        )
        let new = Observation(
            propertyID: propertyID, createdAt: Date(timeIntervalSince1970: 200),
            statement: "New", status: .active
        )
        let required = Observation(
            propertyID: propertyID, statement: "Required", status: .resolutionRequired
        )
        let resolved = Observation(
            propertyID: propertyID, statement: "Resolved", status: .resolved,
            resolvedInSessionID: currentID
        )
        let resolvedFromRequired = Observation(
            propertyID: propertyID, statement: "Resolved required", status: .resolved,
            resolvedInSessionID: currentID,
            historyEvents: [ObservationHistoryEvent(
                sessionID: currentID, kind: .resolved,
                beforeValue: Observation.Status.resolutionRequired.issueStatusValue
            )]
        )
        let snapshot = ActiveIssueListPolicy().snapshot(
            from: [new, required, resolvedFromRequired, old, resolved],
            currentSessionID: currentID,
            currentSessionStart: Date(timeIntervalSince1970: 150),
            portalReconciliationInProgress: false
        )

        XCTAssertTrue(snapshot.active.contains { $0.id == old.id })
        XCTAssertTrue(snapshot.active.contains { $0.id == new.id })
        XCTAssertTrue(snapshot.active.contains { $0.id == resolved.id })
        XCTAssertFalse(snapshot.active.contains { $0.id == resolvedFromRequired.id })
        XCTAssertEqual(snapshot.resolutionRequired.map(\.id), [required.id])
        XCTAssertEqual(snapshot.carryoverCount, 1)
    }

    func testPortalReconciliationTemporarilyHidesOnlyUnupdatedCarryover() {
        let propertyID = UUID()
        let currentID = UUID()
        let old = Observation(
            propertyID: propertyID, createdAt: Date(timeIntervalSince1970: 100),
            statement: "Old", status: .active
        )
        let updated = Observation(
            propertyID: propertyID, createdAt: Date(timeIntervalSince1970: 110),
            statement: "Updated", status: .active, updatedInSessionID: currentID
        )
        let new = Observation(
            propertyID: propertyID, createdAt: Date(timeIntervalSince1970: 210),
            statement: "New", status: .active
        )

        let snapshot = ActiveIssueListPolicy().snapshot(
            from: [new, old, updated],
            currentSessionID: currentID,
            currentSessionStart: Date(timeIntervalSince1970: 200),
            portalReconciliationInProgress: true
        )

        XCTAssertEqual(snapshot.active.map(\.id), [updated.id, new.id])
        XCTAssertEqual(snapshot.carryoverCount, 1)
    }
}
