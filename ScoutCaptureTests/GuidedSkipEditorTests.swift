import XCTest
import SwiftUI
@testable import ScoutCapture

final class GuidedSkipEditorTests: XCTestCase {
    @MainActor
    func testGuidedActionsFitCompactRows() throws {
        let sessionID = UUID()
        let cache = AssetImageCache()
        for width: CGFloat in [296, 369, 416] {
            let rows = VStack(spacing: 10) {
                ForEach(0..<3) { index in
                    GuidedChecklistRow(
                        guidedShot: GuidedShot(title: "North overview", building: "B1",
                            targetElevation: "North", detailType: "Overview", angleIndex: 1,
                            skipReason: index == 1 ? .obstructed : nil, skipSessionID: sessionID),
                        resolvedThumbnailPath: nil, referencePath: nil, currentSessionID: sessionID,
                        isBaselineSession: false, allowReferenceFallback: true,
                        isCapturedInCurrentSession: index == 2, uploadState: nil,
                        canRetire: true, isInteractionEnabled: true, onTapRow: {},
                        refreshToken: sessionID, cache: cache,
                        thumbnailAvailabilityRequester: NoopCameraThumbnailAvailabilityRequester(),
                        noteCount: index, onNote: {}, onTapSkip: {}, onTapRetake: {},
                        onTapUndoSkip: {}, onTapViewReferenceImage: {}, onTapViewCapturedImage: {},
                        onTapRetire: {}, onTapReclassify: {}, compactContextAngle: true)
                }
            }
            .background(Color(white: 0.14))
            .environment(\.colorScheme, .dark)
            let renderer = ImageRenderer(content: rows)
            renderer.proposedSize = ProposedViewSize(width: width, height: nil)
            renderer.scale = 2
            let image = try XCTUnwrap(renderer.uiImage)
            XCTAssertEqual(image.size.width, width, accuracy: 1)
            let attachment = XCTAttachment(image: image)
            attachment.name = "Guided actions at \(Int(width)) points"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    private enum StoreFailure: Error { case failed }

    private final class FakeRepository: GuidedShotRepository {
        var shots: [GuidedShot]
        var saveCount = 0
        var shouldFailSave = false

        init(_ shots: [GuidedShot]) { self.shots = shots }

        func fetch(propertyID: UUID) throws -> [GuidedShot] { shots }

        func save(_ shots: [GuidedShot], propertyID: UUID) throws {
            if shouldFailSave { throw StoreFailure.failed }
            self.shots = shots
            saveCount += 1
        }
    }

    func testSkipPersistsReasonSessionAndTrimmedOtherNote() throws {
        let row = GuidedShot(title: "North overview", shot: Shot(), isCompleted: true)
        let unrelated = GuidedShot(title: "East overview")
        let repository = FakeRepository([row, unrelated])
        let editor = GuidedSkipEditor(repository: repository)
        let propertyID = UUID()
        let sessionID = UUID()

        XCTAssertTrue(try editor.skip(
            propertyID: propertyID, sessionID: sessionID,
            guidedShotID: row.id, reason: .other, otherNote: "  access blocked \n"
        ))
        XCTAssertEqual(repository.saveCount, 1)
        XCTAssertEqual(repository.shots[0].skipReason, .other)
        XCTAssertEqual(repository.shots[0].skipReasonNote, "access blocked")
        XCTAssertEqual(repository.shots[0].skipSessionID, sessionID)
        XCTAssertNil(repository.shots[0].shot)
        let saved = try JSONEncoder().encode(repository.shots)
        repository.shots = try JSONDecoder().decode([GuidedShot].self, from: saved)
        XCTAssertEqual(repository.shots[0].noteShotID, row.shot?.id)
        XCTAssertTrue(try editor.undoSkip(propertyID: propertyID, guidedShotID: row.id))
        XCTAssertEqual(repository.shots[0].noteShotID, row.shot?.id)
        XCTAssertFalse(repository.shots[0].isCompleted)
        XCTAssertEqual(repository.shots[1], unrelated)
    }

    func testNonOtherReasonDropsOldNoteAndUndoOnlyClearsSkipFields() throws {
        let sessionID = UUID()
        let row = GuidedShot(
            title: "North overview", building: "B1",
            skipReason: .other, skipReasonNote: "old", skipSessionID: UUID()
        )
        let repository = FakeRepository([row])
        let editor = GuidedSkipEditor(repository: repository)
        let propertyID = UUID()

        XCTAssertTrue(try editor.skip(
            propertyID: propertyID, sessionID: sessionID,
            guidedShotID: row.id, reason: .obstructed, otherNote: "ignored"
        ))
        XCTAssertEqual(repository.shots[0].skipReason, .obstructed)
        XCTAssertNil(repository.shots[0].skipReasonNote)
        XCTAssertTrue(try editor.undoSkip(propertyID: propertyID, guidedShotID: row.id))
        XCTAssertNil(repository.shots[0].skipReason)
        XCTAssertNil(repository.shots[0].skipReasonNote)
        XCTAssertNil(repository.shots[0].skipSessionID)
        XCTAssertEqual(repository.shots[0].building, "B1")
        XCTAssertEqual(repository.saveCount, 2)
    }

    func testMissingRowDoesNotWriteAndStoreFailurePropagates() throws {
        let row = GuidedShot(title: "North overview")
        let repository = FakeRepository([row])
        let editor = GuidedSkipEditor(repository: repository)
        let propertyID = UUID()
        XCTAssertFalse(try editor.skip(
            propertyID: propertyID, sessionID: UUID(), guidedShotID: UUID(),
            reason: .inaccessible, otherNote: nil
        ))
        XCTAssertFalse(try editor.undoSkip(propertyID: propertyID, guidedShotID: UUID()))
        XCTAssertEqual(repository.saveCount, 0)

        repository.shouldFailSave = true
        XCTAssertThrowsError(try editor.skip(
            propertyID: propertyID, sessionID: UUID(), guidedShotID: row.id,
            reason: .safetyConcern, otherNote: nil
        ))
        XCTAssertEqual(repository.shots[0], row)
    }
}
