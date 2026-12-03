import XCTest
@testable import ScoutCapture

final class IssueViewerPhotoSelectionPolicyTests: XCTestCase {
    func testReferenceUsesArmedThenResolvedThenEarliestPhoto() {
        let earlier = Shot(capturedAt: Date(timeIntervalSince1970: 100), imageLocalIdentifier: " /earlier.jpg ")
        let later = Shot(capturedAt: Date(timeIntervalSince1970: 200), imageLocalIdentifier: "/later.jpg")
        let issue = Observation(propertyID: UUID(), shots: [later, earlier])
        let policy = IssueViewerPhotoSelectionPolicy()

        XCTAssertEqual(policy.localIdentifier(
            for: issue, isCaptured: false, currentSessionID: nil,
            preferredReferencePath: " /armed.jpg ", resolvedReferencePath: "/resolved.jpg"
        ), "/armed.jpg")
        XCTAssertEqual(policy.localIdentifier(
            for: issue, isCaptured: false, currentSessionID: nil,
            preferredReferencePath: nil, resolvedReferencePath: " /resolved.jpg "
        ), "/resolved.jpg")
        XCTAssertEqual(policy.localIdentifier(
            for: issue, isCaptured: false, currentSessionID: nil,
            preferredReferencePath: nil, resolvedReferencePath: nil
        ), "/earlier.jpg")
    }

    func testCapturedUsesCurrentSessionLinkedPhotoRegardlessOfReferenceOverrides() {
        let sessionID = UUID()
        let linked = Shot(imageLocalIdentifier: "/captured.jpg")
        let issue = Observation(
            propertyID: UUID(), linkedShotID: linked.id,
            updatedInSessionID: sessionID, shots: [linked]
        )
        let policy = IssueViewerPhotoSelectionPolicy()

        XCTAssertEqual(policy.localIdentifier(
            for: issue, isCaptured: true, currentSessionID: sessionID,
            preferredReferencePath: "/armed.jpg", resolvedReferencePath: "/resolved.jpg"
        ), "/captured.jpg")
        XCTAssertNil(policy.localIdentifier(
            for: issue, isCaptured: true, currentSessionID: UUID(),
            preferredReferencePath: "/armed.jpg", resolvedReferencePath: "/resolved.jpg"
        ))
    }
}
