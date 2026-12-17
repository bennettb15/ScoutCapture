import XCTest
@testable import ScoutCapture

final class GuidedCaptureRowPolicyTests: XCTestCase {
    func testNoteTargetsDisplayedPhotoThroughCaptureAndRetake() {
        var row = GuidedShot(title: "Roof")
        let reference = UUID()
        row.referenceShotID = reference
        XCTAssertEqual(row.noteShotID, reference)
        let captured = Shot(imageLocalIdentifier: "capture")
        row.shot = captured
        XCTAssertEqual(row.noteShotID, captured.id)
        let replacement = Shot(imageLocalIdentifier: "replacement")
        row.shot = replacement
        XCTAssertEqual(row.noteShotID, replacement.id)
        row.shot = nil
        XCTAssertEqual(row.noteShotID, reference)
    }

    func testCaptureCompletesSkippedRowAndSetsMissingReference() {
        let sessionID = UUID()
        let row = GuidedShot(title: "Angle", angleIndex: nil,
                             skipReason: .obstructed, skipSessionID: sessionID)
        let photo = Shot(imageLocalIdentifier: "new-photo")

        let result = GuidedCaptureRowPolicy.apply(
            to: [row], guidedShotID: row.id, shot: photo,
            referenceImagePath: "  reference.jpg  ", expectedRetakeShotID: nil,
            capturedInCurrentSession: { _ in false }
        )

        XCTAssertEqual(result?.isRetake, false)
        XCTAssertEqual(result?.rows.first?.shot?.id, photo.id)
        XCTAssertEqual(result?.rows.first?.isCompleted, true)
        XCTAssertEqual(result?.rows.first?.referenceImagePath, "reference.jpg")
        XCTAssertEqual(result?.rows.first?.referenceImageLocalIdentifier, "reference.jpg")
        XCTAssertNil(result?.rows.first?.skipReason)
        XCTAssertNil(result?.rows.first?.skipSessionID)
        XCTAssertEqual(result?.rows.first?.angleIndex, 1)
    }

    func testRetakeRequiresMatchingPriorPhotoAndKeepsReference() {
        let prior = Shot(imageLocalIdentifier: "prior")
        let row = GuidedShot(title: "Angle", referenceImagePath: "original.jpg",
                             shot: prior, isCompleted: true)
        let replacement = Shot(imageLocalIdentifier: "replacement")
        XCTAssertNil(GuidedCaptureRowPolicy.apply(
            to: [row], guidedShotID: row.id, shot: replacement,
            referenceImagePath: nil, expectedRetakeShotID: UUID(),
            capturedInCurrentSession: { _ in false }
        ))

        let result = GuidedCaptureRowPolicy.apply(
            to: [row], guidedShotID: row.id, shot: replacement,
            referenceImagePath: nil, expectedRetakeShotID: prior.id,
            capturedInCurrentSession: { _ in true }
        )
        XCTAssertEqual(result?.isRetake, true)
        XCTAssertEqual(result?.rows.first?.shot?.id, replacement.id)
        XCTAssertEqual(result?.rows.first?.referenceImagePath, "original.jpg")
    }

    func testOrdinaryCaptureRejectsAlreadyCapturedCurrentSessionRow() {
        let row = GuidedShot(title: "Angle", shot: Shot(imageLocalIdentifier: "prior"))
        XCTAssertNil(GuidedCaptureRowPolicy.apply(
            to: [row], guidedShotID: row.id, shot: Shot(),
            referenceImagePath: nil, expectedRetakeShotID: nil,
            capturedInCurrentSession: { _ in true }
        ))
    }
}
