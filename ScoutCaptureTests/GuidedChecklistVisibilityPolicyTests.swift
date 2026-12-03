import XCTest
@testable import ScoutCapture

final class GuidedChecklistVisibilityPolicyTests: XCTestCase {
    func testRetiredRowIsHiddenButKeptInPersistedChecklist() {
        let active = GuidedShot(
            title: "B1 N Overview", building: "B1", targetElevation: "North",
            detailType: "Overview", angleIndex: 1
        )
        let retired = GuidedShot(
            status: .retired, title: "B1 N Sidewalk", building: "B1",
            targetElevation: "North", detailType: "Sidewalk", angleIndex: 1,
            isRetired: true
        )
        let policy = GuidedChecklistVisibilityPolicy()
        let evidence = LocalConflictRules.ActiveFlaggedGuidedSuppressionEvidence()

        let visible = policy.visible(
            from: [active, retired],
            activeFlaggedObservations: [], suppressionEvidence: evidence
        )
        let persisted = policy.persistable(
            from: [active, retired],
            activeFlaggedObservations: [], suppressionEvidence: evidence
        )

        XCTAssertEqual(visible.map(\.id), [active.id])
        XCTAssertEqual(Set(persisted.map(\.id)), Set([active.id, retired.id]))
        XCTAssertTrue(persisted.contains { $0.id == retired.id && $0.isRetired })
    }
}
