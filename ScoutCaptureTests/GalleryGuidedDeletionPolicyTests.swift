import XCTest
@testable import ScoutCapture

final class GalleryGuidedDeletionPolicyTests: XCTestCase {
    func testBaselineDeletionRemovesMatchingRow() {
        let deleted = GuidedShot(title: "Deleted", shot: Shot(imageLocalIdentifier: "image-1"))
        let kept = GuidedShot(title: "Kept", shot: Shot(imageLocalIdentifier: "image-2"))

        let result = GalleryGuidedDeletionPolicy.updatedRows(
            [deleted, kept], deletedImageIDs: ["image-1"], deletedShotIDs: [],
            isBaselineSession: true, baselineKeys: []
        )

        XCTAssertEqual(result?.map(\.id), [kept.id])
    }

    func testLaterSessionClearsBaselineCaptureButRemovesNewRow() {
        let baseline = GuidedShot(title: "Baseline", building: "B1", targetElevation: "North",
                                  detailType: "Overview", angleIndex: 1,
                                  shot: Shot(imageLocalIdentifier: "baseline-image"), isCompleted: true)
        let new = GuidedShot(title: "New", building: "B1", targetElevation: "North",
                             detailType: "Overview", angleIndex: 2,
                             shot: Shot(imageLocalIdentifier: "new-image"), isCompleted: true)

        let result = GalleryGuidedDeletionPolicy.updatedRows(
            [baseline, new], deletedImageIDs: ["baseline-image", "new-image"], deletedShotIDs: [],
            isBaselineSession: false, baselineKeys: ["b1|north|overview|1"]
        )

        XCTAssertEqual(result?.map(\.id), [baseline.id])
        XCTAssertNil(result?.first?.shot)
        XCTAssertEqual(result?.first?.isCompleted, false)
    }

    func testUnmatchedImageDoesNotRequestSave() {
        let row = GuidedShot(title: "Kept", shot: Shot(imageLocalIdentifier: "other"))
        XCTAssertNil(GalleryGuidedDeletionPolicy.updatedRows(
            [row], deletedImageIDs: ["missing"], deletedShotIDs: [],
            isBaselineSession: false, baselineKeys: []
        ))
    }
}
