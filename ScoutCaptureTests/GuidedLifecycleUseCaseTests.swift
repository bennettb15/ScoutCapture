import XCTest
@testable import ScoutCapture

private final class InMemoryGuidedLifecycleStore: GuidedLifecycleStoring {
    let currentActorUserID: UUID? = UUID()
    let row = GuidedShot(title: "B1 North Overview", angleIndex: 1)
    var retiredByUserID: UUID?
    var retiredReason: String?
    var restoredID: UUID?
    var scheduledReasons: [String] = []
    var shouldFail = false

    func retireGuidedShot(
        propertyID: UUID, sessionID: UUID, guidedShotID: UUID,
        reason: String, retiredByUserID: UUID?
    ) throws -> GuidedShot {
        if shouldFail { throw NSError(domain: "GuidedLifecycleStore", code: 1) }
        self.retiredByUserID = retiredByUserID
        retiredReason = reason
        return row
    }

    func restoreGuidedShot(
        propertyID: UUID, sessionID: UUID, guidedShotID: UUID
    ) throws -> GuidedShot {
        if shouldFail { throw NSError(domain: "GuidedLifecycleStore", code: 2) }
        restoredID = guidedShotID
        return row
    }

    func scheduleGuidedLifecycleWrite(
        propertyID: UUID, sessionID: UUID, guidedShot: GuidedShot, reason: String
    ) {
        scheduledReasons.append(reason)
    }
}

final class GuidedLifecycleUseCaseTests: XCTestCase {
    func testRetireAndRestoreScheduleTheirOwnMetadataWrites() throws {
        let store = InMemoryGuidedLifecycleStore()
        let useCase = GuidedLifecycleUseCase(store: store)
        let propertyID = UUID()
        let sessionID = UUID()
        let rowID = UUID()

        _ = try useCase.retire(
            propertyID: propertyID, sessionID: sessionID,
            guidedShotID: rowID, reason: "duplicate"
        )
        _ = try useCase.restore(
            propertyID: propertyID, sessionID: sessionID, guidedShotID: rowID
        )

        XCTAssertEqual(store.retiredByUserID, store.currentActorUserID)
        XCTAssertEqual(store.retiredReason, "duplicate")
        XCTAssertEqual(store.restoredID, rowID)
        XCTAssertEqual(store.scheduledReasons, [
            "guided_lifecycle_retire", "guided_lifecycle_restore"
        ])
    }

    func testFailedLifecycleWriteDoesNotScheduleSync() {
        let store = InMemoryGuidedLifecycleStore()
        store.shouldFail = true
        let useCase = GuidedLifecycleUseCase(store: store)
        XCTAssertThrowsError(try useCase.retire(
            propertyID: UUID(), sessionID: UUID(), guidedShotID: UUID(), reason: "duplicate"
        ))
        XCTAssertTrue(store.scheduledReasons.isEmpty)
    }
}
