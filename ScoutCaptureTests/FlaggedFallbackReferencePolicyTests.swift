import XCTest
@testable import ScoutCapture

final class FlaggedFallbackReferencePolicyTests: XCTestCase {
    func testThumbnailPrefersLinkedShotThenNewestAndRequiresPresentFile() {
        let propertyID = UUID()
        let linked = Shot(capturedAt: Date(timeIntervalSince1970: 100), imageLocalIdentifier: " /linked.jpg ")
        let newest = Shot(capturedAt: Date(timeIntervalSince1970: 200), imageLocalIdentifier: "/new.jpg")
        let linkedIssue = Observation(
            propertyID: propertyID, linkedShotID: linked.id, shots: [newest, linked]
        )
        let policy = FlaggedFallbackReferencePolicy()

        XCTAssertEqual(policy.thumbnailPath(for: linkedIssue, fileExists: { $0 == "/linked.jpg" }), "/linked.jpg")
        XCTAssertNil(policy.thumbnailPath(for: linkedIssue, fileExists: { $0 == "/new.jpg" }))

        let unlinkedIssue = Observation(propertyID: propertyID, shots: [linked, newest])
        XCTAssertEqual(policy.thumbnailPath(for: unlinkedIssue, fileExists: { $0 == "/new.jpg" }), "/new.jpg")
    }

    func testIssueReferenceExcludesCurrentCaptureForUpdatedIssue() {
        let propertyID = UUID()
        let sessionID = UUID()
        let current = Shot(capturedAt: Date(timeIntervalSince1970: 100), imageLocalIdentifier: "/current.jpg")
        let prior = Shot(capturedAt: Date(timeIntervalSince1970: 200), imageLocalIdentifier: "/prior.jpg")
        let issue = Observation(
            propertyID: propertyID, updatedInSessionID: sessionID,
            shots: [prior, current]
        )
        let policy = FlaggedFallbackReferencePolicy()
        let exists: (String) -> Bool = { _ in true }

        XCTAssertEqual(policy.issueReferencePath(
            for: issue, currentSessionID: sessionID,
            currentSessionShotIDs: [current.id], fileExists: exists
        ), "/prior.jpg")
        XCTAssertEqual(policy.issueReferencePath(
            for: issue, currentSessionID: nil,
            currentSessionShotIDs: [current.id], fileExists: exists
        ), "/current.jpg")
        XCTAssertNil(policy.issueReferencePath(
            for: issue, currentSessionID: sessionID,
            currentSessionShotIDs: [current.id], fileExists: { _ in false }
        ))
    }
}
