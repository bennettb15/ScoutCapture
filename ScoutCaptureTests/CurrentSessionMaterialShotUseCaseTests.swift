import XCTest
@testable import ScoutCapture

final class CurrentSessionMaterialShotUseCaseTests: XCTestCase {
    private func shot(sessionID: UUID, path: String) -> ShotMetadata {
        ShotMetadata(
            shotID: UUID(), propertyID: UUID(), sessionID: sessionID,
            createdAt: Date(), updatedAt: Date(),
            building: "B1", elevation: "North", detailType: "Overview",
            angleIndex: 1, shotKey: "B1-N-Overview-1",
            isGuided: true, isFlagged: false,
            issueID: nil, issueStatus: nil, noteText: nil, noteCategory: nil,
            originalFilename: "photo.jpg", originalRelativePath: path,
            originalByteSize: 10, stampedFilename: nil, stampedRelativePath: nil,
            captureMode: nil, lens: nil, exifOrientation: nil,
            latitude: nil, longitude: nil, accuracyMeters: nil,
            imageWidth: nil, imageHeight: nil
        )
    }

    func testCountsOnlyCurrentSessionShotsWithPresentOriginalFiles() {
        let propertyID = UUID()
        let sessionID = UUID()
        let available = shot(sessionID: sessionID, path: " Originals/available.jpg ")
        let missing = shot(sessionID: sessionID, path: "Originals/missing.jpg")
        let blank = shot(sessionID: sessionID, path: "  ")
        let prior = shot(sessionID: UUID(), path: "Originals/available.jpg")
        let files = Files(availablePaths: ["Originals/available.jpg"])

        let result = CurrentSessionMaterialShotUseCase(files: files).shotIDs(
            propertyID: propertyID,
            sessionID: sessionID,
            shots: [available, missing, blank, prior]
        )

        XCTAssertEqual(result, [available.shotID])
        XCTAssertEqual(files.requestedPaths, ["Originals/available.jpg", "Originals/missing.jpg"])
        XCTAssertEqual(files.requestedPropertyIDs, [propertyID, propertyID])
    }

    func testMissingSessionOrMetadataYieldsNoShots() {
        let files = Files(availablePaths: ["Originals/available.jpg"])
        let useCase = CurrentSessionMaterialShotUseCase(files: files)
        let sessionID = UUID()
        let shot = shot(sessionID: sessionID, path: "Originals/available.jpg")

        XCTAssertTrue(useCase.shotIDs(propertyID: UUID(), sessionID: nil, shots: [shot]).isEmpty)
        XCTAssertTrue(useCase.shotIDs(propertyID: UUID(), sessionID: sessionID, shots: nil).isEmpty)
        XCTAssertTrue(files.requestedPaths.isEmpty)
    }
}

private final class Files: CurrentSessionMaterialFileChecking {
    let availablePaths: Set<String>
    var requestedPaths: [String] = []
    var requestedPropertyIDs: [UUID] = []

    init(availablePaths: Set<String>) {
        self.availablePaths = availablePaths
    }

    func cameraSessionRelativeFileURL(
        propertyID: UUID,
        sessionID: UUID,
        relativePath: String
    ) -> URL? {
        requestedPropertyIDs.append(propertyID)
        requestedPaths.append(relativePath)
        return availablePaths.contains(relativePath)
            ? URL(fileURLWithPath: "/test/\(relativePath)")
            : nil
    }
}
