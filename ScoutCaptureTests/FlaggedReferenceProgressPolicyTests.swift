import XCTest
@testable import ScoutCapture

final class FlaggedReferenceProgressPolicyTests: XCTestCase {
    func testCountsOnlyPriorIssuesStillNeedingCurrentSessionCapture() {
        let propertyID = UUID()
        let sessionID = UUID()
        let previousSessionID = UUID()
        let start = Date(timeIntervalSince1970: 200)
        let old = Date(timeIntervalSince1970: 100)
        let new = Date(timeIntervalSince1970: 250)
        let pending = Observation(propertyID: propertyID, createdAt: old, status: .active)
        let captured = Observation(
            propertyID: propertyID, createdAt: old, status: .resolutionRequired,
            historyEvents: [ObservationHistoryEvent(sessionID: sessionID, kind: .captured)]
        )
        let retaken = Observation(
            propertyID: propertyID, createdAt: old, status: .active,
            historyEvents: [ObservationHistoryEvent(sessionID: sessionID, kind: .retake)]
        )
        let resolved = Observation(
            propertyID: propertyID, createdAt: old, status: .resolved,
            resolvedInSessionID: sessionID
        )
        let priorCaptureOnly = Observation(
            propertyID: propertyID, createdAt: old, status: .active,
            historyEvents: [ObservationHistoryEvent(sessionID: previousSessionID, kind: .captured)]
        )
        let newlyCreated = Observation(propertyID: propertyID, createdAt: new, status: .active)
        let inactive = Observation(propertyID: propertyID, createdAt: old, status: .pendingReview)

        let result = FlaggedReferenceProgressPolicy().snapshot(
            from: [pending, captured, retaken, resolved, priorCaptureOnly, newlyCreated, inactive],
            currentSessionID: sessionID,
            currentSessionStart: start
        )

        XCTAssertEqual(result.referenceIDs, Set([pending.id, captured.id, retaken.id, resolved.id, priorCaptureOnly.id]))
        XCTAssertEqual(result.updatedIDs, Set([captured.id, retaken.id, resolved.id]))
        XCTAssertEqual(result.pendingCount, 2)
    }
}
