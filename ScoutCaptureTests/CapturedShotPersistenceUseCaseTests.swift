import XCTest
@testable import ScoutCapture

private final class InMemoryCapturedShotStore: CapturedShotPersisting {
    var events: [String] = []
    var failPersist = false
    var replacedGuidedKey: Bool?

    func cameraPersistCapturedShot(
        _ shot: ShotMetadata, propertyID: UUID, sessionID: UUID,
        captureProfile: CaptureProfile, replaceGuidedKey: Bool
    ) throws -> Int {
        events.append("persist")
        replacedGuidedKey = replaceGuidedKey
        if failPersist { throw NSError(domain: "InMemoryCapturedShotStore", code: 1) }
        return 2
    }

    func scheduleInitialShotMetadataWrite(propertyID: UUID, sessionID: UUID, shotID: UUID) {
        events.append("schedule")
    }

    func refreshDraftBadgeAfterCapture(propertyID: UUID, sessionID: UUID) {
        events.append("badge")
    }

    func promoteActiveCaptureLockAfterCapture() {
        events.append("lock")
    }

    func uploadCapturedMedia(propertyID: UUID, sessionID: UUID, shotID: UUID) {
        events.append("upload")
    }
}

final class CapturedShotPersistenceUseCaseTests: XCTestCase {
    private func metadata() -> ShotMetadata {
        let propertyID = UUID()
        let sessionID = UUID()
        return ShotMetadata(
            shotID: UUID(), propertyID: propertyID, sessionID: sessionID,
            createdAt: Date(timeIntervalSince1970: 100),
            updatedAt: Date(timeIntervalSince1970: 100),
            building: "B1", elevation: "North", detailType: "Overview", angleIndex: 1,
            shotKey: ShotMetadata.makeShotKey(
                building: "B1", elevation: "North", detailType: "Overview", angleIndex: 1
            ),
            isGuided: true, isFlagged: false, issueID: nil, issueStatus: nil,
            noteText: nil, noteCategory: nil,
            originalFilename: "photo.jpg", originalRelativePath: "Originals/photo.jpg",
            originalByteSize: 10, stampedFilename: nil, stampedRelativePath: nil,
            captureMode: nil, lens: nil, exifOrientation: nil,
            latitude: nil, longitude: nil, accuracyMeters: nil,
            imageWidth: nil, imageHeight: nil
        )
    }

    func testLocalSavePrecedesUiCallbackAndCloudFollowUp() throws {
        let store = InMemoryCapturedShotStore()
        let count = try CapturedShotPersistenceUseCase(store: store).persist(
            metadata(), captureProfile: .residential, replaceGuidedKey: true
        ) { savedCount in
            XCTAssertEqual(savedCount, 2)
            store.events.append("callback")
        }

        XCTAssertEqual(count, 2)
        XCTAssertTrue(store.replacedGuidedKey == true)
        XCTAssertEqual(store.events, [
            "persist", "callback", "schedule", "badge", "lock", "upload"
        ])
    }

    func testFailedLocalSaveDoesNotScheduleOrUpload() {
        let store = InMemoryCapturedShotStore()
        store.failPersist = true
        XCTAssertThrowsError(try CapturedShotPersistenceUseCase(store: store).persist(
            metadata(), captureProfile: .residential, replaceGuidedKey: false
        ) { _ in
            store.events.append("callback")
        })
        XCTAssertEqual(store.events, ["persist"])
    }
}
