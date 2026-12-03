import XCTest
@testable import ScoutCapture

final class GuidedReferenceBackfillUseCaseTests: XCTestCase {
    func testBackfillsOnlyMissingReferenceAndSavesChecklist() throws {
        let propertyID = UUID()
        let session = Session(propertyID: propertyID)
        let missing = GuidedShot(title: "Missing", shot: Shot(imageLocalIdentifier: "photo"))
        let existing = GuidedShot(title: "Existing", referenceImagePath: "/existing.jpg",
                                  shot: Shot(imageLocalIdentifier: "other"))
        let store = BackfillChecklistStore(rows: [missing, existing], session: session)
        let photoReader = BackfillPhotoReader()
        let imageStore = BackfillImageStore()
        let useCase = GuidedReferenceBackfillUseCase(
            checklistStore: store, photoReader: photoReader,
            referenceImage: GuidedReferenceImageUseCase(
                encoder: BackfillEncoder(), store: imageStore
            )
        )

        let result = try useCase.backfill(propertyID: propertyID, sessionID: session.id)

        XCTAssertEqual(result?.first?.referenceImagePath, "/backfilled.jpg")
        XCTAssertEqual(result?.first?.referenceImageLocalIdentifier, "photo")
        XCTAssertEqual(result?.last?.referenceImagePath, "/existing.jpg")
        XCTAssertEqual(photoReader.requestedIDs, ["photo"])
        XCTAssertEqual(imageStore.savedRowIDs, [missing.id])
        XCTAssertEqual(store.saveCount, 1)
        XCTAssertEqual(store.syncedSessionIDs, [session.id])
    }

    func testUnavailableOriginalDoesNotSaveChecklist() throws {
        let propertyID = UUID()
        let session = Session(propertyID: propertyID)
        let row = GuidedShot(title: "Missing", shot: Shot(imageLocalIdentifier: "missing"))
        let store = BackfillChecklistStore(rows: [row], session: session)
        let useCase = GuidedReferenceBackfillUseCase(
            checklistStore: store, photoReader: BackfillPhotoReader(available: false),
            referenceImage: GuidedReferenceImageUseCase(
                encoder: BackfillEncoder(), store: BackfillImageStore()
            )
        )
        XCTAssertNil(try useCase.backfill(propertyID: propertyID, sessionID: session.id))
        XCTAssertEqual(store.saveCount, 0)
    }
}

private final class BackfillChecklistStore: GuidedSkipStore {
    var rows: [GuidedShot]
    let session: Session
    var saveCount = 0
    var syncedSessionIDs: [UUID] = []

    init(rows: [GuidedShot], session: Session) {
        self.rows = rows
        self.session = session
    }

    func cameraGuidedShots(propertyID: UUID) throws -> [GuidedShot] { rows }
    func cameraLocalSessions(propertyID: UUID) -> [Session] { [session] }

    func cameraSaveGuidedShots(_ shots: [GuidedShot], propertyID: UUID) throws {
        rows = shots
        saveCount += 1
    }

    func cameraSyncGuidedShotsToSessionMetadata(
        propertyID: UUID, sessionID: UUID, guidedShots: [GuidedShot]
    ) throws {
        syncedSessionIDs.append(sessionID)
    }
}

private final class BackfillPhotoReader: OriginalPhotoDataReading {
    let available: Bool
    var requestedIDs: [String] = []

    init(available: Bool = true) { self.available = available }

    func data(for localIdentifier: String) -> Data? {
        requestedIDs.append(localIdentifier)
        return available ? Data([1]) : nil
    }
}

private struct BackfillEncoder: GuidedReferenceJPEGEncoding {
    func jpegData(from imageData: Data) -> Data? { Data([2]) }
}

private final class BackfillImageStore: GuidedReferenceImageStoring {
    var savedRowIDs: [UUID] = []

    func saveJPEG(_ data: Data, guidedShotID: UUID) throws -> URL {
        savedRowIDs.append(guidedShotID)
        return URL(fileURLWithPath: "/backfilled.jpg")
    }
}
