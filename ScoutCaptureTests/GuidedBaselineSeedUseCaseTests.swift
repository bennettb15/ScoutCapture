import XCTest
@testable import ScoutCapture

private struct InMemoryGuidedReferenceFileChecker: GuidedReferenceFileChecking {
    let existingPaths: Set<String>

    func guidedReferenceFileExists(atPath path: String) -> Bool {
        existingPaths.contains(path)
    }
}

final class GuidedBaselineSeedUseCaseTests: XCTestCase {
    private func shot(
        createdAt: TimeInterval,
        flagged: Bool = false,
        stampedPath: String? = "Stamped/photo.jpg"
    ) -> ShotMetadata {
        let propertyID = UUID()
        let sessionID = UUID()
        return ShotMetadata(
            shotID: UUID(), propertyID: propertyID, sessionID: sessionID,
            createdAt: Date(timeIntervalSince1970: createdAt),
            updatedAt: Date(timeIntervalSince1970: createdAt),
            building: "B1", elevation: "North", detailType: "Overview",
            angleIndex: 1, shotKey: "b1|north|overview|1",
            isGuided: true, isFlagged: flagged,
            issueID: flagged ? UUID() : nil, issueStatus: flagged ? "active" : nil,
            noteText: nil, noteCategory: nil,
            originalFilename: "photo.jpg", originalRelativePath: "Originals/photo.jpg",
            originalByteSize: 10,
            stampedFilename: stampedPath == nil ? nil : "photo.jpg",
            stampedRelativePath: stampedPath,
            captureMode: nil, lens: nil, exifOrientation: nil,
            latitude: nil, longitude: nil, accuracyMeters: nil,
            imageWidth: nil, imageHeight: nil
        )
    }

    func testSeedsOrdinaryGuidedPhotosInCaptureOrderAndPrefersStampedReference() {
        let folder = URL(fileURLWithPath: "/test/session", isDirectory: true)
        let older = shot(createdAt: 100)
        let newer = shot(createdAt: 200)
        let flagged = shot(createdAt: 50, flagged: true)
        let useCase = GuidedBaselineSeedUseCase(fileChecker: InMemoryGuidedReferenceFileChecker(
            existingPaths: ["/test/session/Stamped/photo.jpg", "/test/session/Originals/photo.jpg"]
        ))

        let result = useCase.seed(from: [newer, flagged, older], sessionFolderURL: folder)

        XCTAssertEqual(result.map(\.id), [older.shotID, newer.shotID])
        XCTAssertEqual(result.first?.referenceImagePath, "/test/session/Stamped/photo.jpg")
        XCTAssertEqual(result.first?.title, "B1 N Overview")
        XCTAssertNil(result.first?.shot)
        XCTAssertEqual(result.first?.isCompleted, false)
    }

    func testFallsBackToOriginalAndAllowsMissingReference() {
        let folder = URL(fileURLWithPath: "/test/session", isDirectory: true)
        let photo = shot(createdAt: 100)
        let originalOnly = GuidedBaselineSeedUseCase(
            fileChecker: InMemoryGuidedReferenceFileChecker(
                existingPaths: ["/test/session/Originals/photo.jpg"]
            )
        ).seed(from: [photo], sessionFolderURL: folder)
        XCTAssertEqual(originalOnly.first?.referenceImagePath, "/test/session/Originals/photo.jpg")

        let missing = GuidedBaselineSeedUseCase(
            fileChecker: InMemoryGuidedReferenceFileChecker(existingPaths: [])
        ).seed(from: [photo], sessionFolderURL: folder)
        XCTAssertNil(missing.first?.referenceImagePath)
        XCTAssertEqual(missing.first?.id, photo.shotID)
    }
}
