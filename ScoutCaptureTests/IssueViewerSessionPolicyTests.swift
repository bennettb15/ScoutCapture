import XCTest
@testable import ScoutCapture

final class IssueViewerSessionPolicyTests: XCTestCase {
    func testCapturedPrefersUpdateThenResolutionThenCurrentSession() {
        let originalID = UUID()
        let updateID = UUID()
        let resolutionID = UUID()
        let currentID = UUID()
        let issue = Observation(
            propertyID: UUID(), sessionID: originalID,
            updatedInSessionID: updateID,
            resolvedInSessionID: resolutionID
        )
        let policy = IssueViewerSessionPolicy()

        XCTAssertEqual(policy.sessionID(for: issue, isCaptured: true, currentSessionID: currentID), updateID)
        var resolvedOnly = issue
        resolvedOnly.updatedInSessionID = nil
        XCTAssertEqual(policy.sessionID(for: resolvedOnly, isCaptured: true, currentSessionID: currentID), resolutionID)
        resolvedOnly.resolvedInSessionID = nil
        XCTAssertEqual(policy.sessionID(for: resolvedOnly, isCaptured: true, currentSessionID: currentID), currentID)
    }

    func testReferencePrefersOriginalThenUpdateThenCurrentSession() {
        let originalID = UUID()
        let updateID = UUID()
        let currentID = UUID()
        let issue = Observation(
            propertyID: UUID(), sessionID: originalID,
            updatedInSessionID: updateID
        )
        let policy = IssueViewerSessionPolicy()

        XCTAssertEqual(policy.sessionID(for: issue, isCaptured: false, currentSessionID: currentID), originalID)
        let withoutOriginal = Observation(
            propertyID: UUID(), updatedInSessionID: updateID
        )
        XCTAssertEqual(policy.sessionID(for: withoutOriginal, isCaptured: false, currentSessionID: currentID), updateID)
        let currentOnly = Observation(propertyID: UUID())
        XCTAssertEqual(policy.sessionID(for: currentOnly, isCaptured: false, currentSessionID: currentID), currentID)
    }
}
