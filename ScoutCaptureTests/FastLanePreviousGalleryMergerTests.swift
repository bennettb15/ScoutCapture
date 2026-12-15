import XCTest
@testable import ScoutCapture

@MainActor
final class FastLanePreviousGalleryMergerTests: XCTestCase {
    private func asset(_ path: String, at date: Date) -> ReportAsset {
        let url = URL(fileURLWithPath: path)
        return ReportAsset(
            localIdentifier: path, fileURL: url, creationDate: date,
            pixelWidth: 0, pixelHeight: 0, originalFilename: url.lastPathComponent
        )
    }

    private func metadata(_ note: String) -> FastLaneGalleryMetadata {
        FastLaneGalleryMetadata(
            propertyName: "Test", building: "B1", elevation: "North",
            detail: "Overview", angleIndex: 1, flaggedNote: note
        )
    }

    func testPrimaryPhotoWinsOverDuplicateReferenceAndLastPrimaryRecordWins() {
        let a = "/photos/a.jpg"
        let b = "/photos/b.jpg"
        let c = "/photos/c.jpg"
        let primaryRequest = FastLaneMediaRestoreRequest(
            propertyID: UUID(), sessionID: UUID(), shotID: UUID(), relativePathOverride: "Originals/a.jpg"
        )
        let fallbackRequest = FastLaneMediaRestoreRequest(
            propertyID: UUID(), sessionID: UUID(), shotID: UUID(), relativePathOverride: "Originals/c.jpg"
        )
        let primary = FastLanePreviousGalleryGroup(
            assets: [
                asset(a, at: Date(timeIntervalSinceReferenceDate: 10)),
                asset(a, at: Date(timeIntervalSinceReferenceDate: 20)),
                asset(b, at: Date(timeIntervalSinceReferenceDate: 30))
            ],
            metadata: [a: metadata("primary"), b: metadata("b")],
            requests: [primaryRequest]
        )
        let fallback = FastLanePreviousGalleryGroup(
            assets: [
                asset(a, at: Date(timeIntervalSinceReferenceDate: 5)),
                asset(c, at: Date(timeIntervalSinceReferenceDate: 25))
            ],
            metadata: [a: metadata("fallback"), c: metadata("c")],
            requests: [fallbackRequest]
        )
        let result = FastLanePreviousGalleryMerger().merge(primary: primary, fallback: fallback)
        XCTAssertEqual(result.assets.map(\.localIdentifier), [a, c, b])
        XCTAssertEqual(result.assets.first?.creationDate, Date(timeIntervalSinceReferenceDate: 20))
        XCTAssertEqual(result.metadata[a]?.flaggedNote, "primary")
        XCTAssertEqual(result.metadata[c]?.flaggedNote, "c")
        XCTAssertEqual(result.requests, [primaryRequest, fallbackRequest])
    }

    func testCarriedForwardReferenceDoesNotDuplicateSameShotAtDifferentPath() {
        let shotID = UUID()
        let otherShotID = UUID()
        let primaryPath = "/completed/Originals/one.jpg"
        let copiedPath = "/baseline/Originals/one.jpg"
        let distinctPath = "/baseline/Originals/two.jpg"
        let date = Date(timeIntervalSinceReferenceDate: 10)
        let primary = FastLanePreviousGalleryGroup(
            assets: [asset(primaryPath, at: date)],
            metadata: [primaryPath: metadata("completed")],
            requests: [],
            shotIDByAssetID: [primaryPath: shotID]
        )
        let fallback = FastLanePreviousGalleryGroup(
            assets: [asset(copiedPath, at: date), asset(distinctPath, at: date)],
            metadata: [copiedPath: metadata("duplicate"), distinctPath: metadata("distinct")],
            requests: [],
            shotIDByAssetID: [copiedPath: shotID, distinctPath: otherShotID]
        )

        let result = FastLanePreviousGalleryMerger().merge(primary: primary, fallback: fallback)

        XCTAssertEqual(Set(result.assets.map(\.localIdentifier)), Set([primaryPath, distinctPath]))
        XCTAssertEqual(result.assets.count, 2)
        XCTAssertEqual(result.metadata[primaryPath]?.flaggedNote, "completed")
        XCTAssertNil(result.metadata[copiedPath])
        XCTAssertEqual(result.shotIDByAssetID[distinctPath], otherShotID)
    }

    func testFallbackFillsEmptyCompletedSessionInStableOrder() {
        let date = Date(timeIntervalSinceReferenceDate: 10)
        let fallback = FastLanePreviousGalleryGroup(
            assets: [asset("/photos/z.jpg", at: date), asset("/photos/a.jpg", at: date)],
            metadata: [:], requests: []
        )
        let result = FastLanePreviousGalleryMerger().merge(
            primary: FastLanePreviousGalleryGroup(assets: [], metadata: [:], requests: []),
            fallback: fallback
        )
        XCTAssertEqual(result.assets.map(\.localIdentifier), ["/photos/a.jpg", "/photos/z.jpg"])
    }

    func testServerGuidedSelectionDropsOlderAngleButKeepsDistinctIssuePhoto() {
        let oldAngle = UUID()
        let replacement = UUID()
        let issue = UUID()
        let oldPath = "/completed/old-angle.jpg"
        let replacementPath = "/follow-up/new-angle.jpg"
        let issuePath = "/completed/issue.jpg"
        let group = FastLanePreviousGalleryGroup(
            assets: [
                asset(oldPath, at: Date(timeIntervalSinceReferenceDate: 10)),
                asset(replacementPath, at: Date(timeIntervalSinceReferenceDate: 20)),
                asset(issuePath, at: Date(timeIntervalSinceReferenceDate: 30))
            ],
            metadata: [oldPath: metadata(""), replacementPath: metadata(""), issuePath: metadata("issue")],
            requests: [],
            shotIDByAssetID: [oldPath: oldAngle, replacementPath: replacement, issuePath: issue],
            guidedShotIDByAssetID: [oldPath: oldAngle, replacementPath: replacement]
        )

        let filter = FastLanePreviousGalleryCanonicalGuidedFilter()
        XCTAssertEqual(filter.filter(group, allowedShotIDs: nil).assets.count, 3)
        let selected = filter.filter(group, allowedShotIDs: [replacement])
        XCTAssertEqual(selected.assets.map(\.localIdentifier), [replacementPath, issuePath])
        XCTAssertNil(selected.metadata[oldPath])
        XCTAssertEqual(selected.shotIDByAssetID[issuePath], issue)
    }
}
