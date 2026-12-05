import XCTest
@testable import ScoutCapture

@MainActor
final class FastLaneProjectedReferenceGalleryTests: XCTestCase {
    func testProjectsOlderGuidedAndActiveIssueReferencesInDateOrderWithoutDuplicates() {
        let propertyID = UUID()
        let guided = GuidedShot(
            title: "North Overview", building: "B1", targetElevation: "North",
            detailType: "Overview", angleIndex: 1,
            labelEditedAt: Date(timeIntervalSinceReferenceDate: 10)
        )
        let duplicate = GuidedShot(
            title: "Duplicate", building: "B1", targetElevation: "North",
            detailType: "Overview", angleIndex: 1,
            labelEditedAt: Date(timeIntervalSinceReferenceDate: 20)
        )
        let activeIssue = Observation(
            propertyID: propertyID,
            updatedAt: Date(timeIntervalSinceReferenceDate: 30),
            statement: "Loose trim", status: .active
        )
        let resolvedIssue = Observation(
            propertyID: propertyID,
            updatedAt: Date(timeIntervalSinceReferenceDate: 40),
            statement: "Resolved", status: .resolved
        )
        let paths = ["/older/guided.jpg", "/older/issue.jpg"]
        let items = FastLaneProjectedReferenceGalleryProjector().project(
            sessionType: .fullDocumentation,
            guidedShots: [guided, duplicate],
            observations: [resolvedIssue, activeIssue],
            guidedReferencePath: { _ in paths[0] },
            issueReferencePath: { $0.id == activeIssue.id ? paths[1] : "/older/resolved.jpg" },
            existingLocalPath: { candidate in candidate.flatMap { paths.contains($0) ? $0 : nil } },
            belongsToCurrentSession: { $0.contains("/current/") }
        )
        XCTAssertEqual(items.map { $0.asset.localIdentifier }, paths)
        XCTAssertEqual(items.map { $0.asset.creationDate }, [
            Date(timeIntervalSinceReferenceDate: 10),
            Date(timeIntervalSinceReferenceDate: 30)
        ])
    }

    func testScopedGuidedReferenceKeepsShotIdentityFromOriginalFilename() {
        let shotID = UUID()
        let path = "/older/Originals/\(shotID.uuidString).jpg"
        let guided = GuidedShot(title: "North Overview")
        XCTAssertNil(guided.shot)

        let items = FastLaneProjectedReferenceGalleryProjector().project(
            sessionType: .fullDocumentation,
            guidedShots: [guided], observations: [],
            guidedReferencePath: { _ in path },
            issueReferencePath: { _ in nil },
            existingLocalPath: { $0 },
            belongsToCurrentSession: { _ in false }
        )

        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items.first?.shotID, shotID)
    }

    func testPunchlistExcludesGuidedAndCurrentSessionImages() {
        let guided = GuidedShot(title: "Guided")
        let activeIssue = Observation(propertyID: UUID(), statement: "Issue", status: .active)
        let items = FastLaneProjectedReferenceGalleryProjector().project(
            sessionType: .punchlistVisit,
            guidedShots: [guided], observations: [activeIssue],
            guidedReferencePath: { _ in "/older/guided.jpg" },
            issueReferencePath: { _ in "/current/issue.jpg" },
            existingLocalPath: { $0 },
            belongsToCurrentSession: { $0.contains("/current/") }
        )
        XCTAssertTrue(items.isEmpty)
    }
}
