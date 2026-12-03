import Foundation
import XCTest
@testable import ScoutCapture

final class SessionSnapshotUploadRetryItemFactoryTests: XCTestCase {
    func testCompletedWorkAndStatusUseSameCheckpointIdentity() {
        let endedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let session = Session(propertyID: UUID(), status: .completed, endedAt: endedAt, isSealed: true)
        let orgID = UUID(), snapshotID = UUID()
        let item = SessionSnapshotUploadRetryItemFactory.forCompletedSession(
            session, orgID: orgID, triggerSource: "completion",
            archivePath: "/archive.zip", storageBucket: "snapshots",
            storagePath: "orgs/test/snapshot.json", snapshotID: snapshotID,
            generatedAt: endedAt, sourceDeviceID: "phone"
        )
        let status = SessionSnapshotUploadStatusRecordFactory.forCompletedSession(
            session, orgID: orgID, triggerSource: "completion", snapshotID: snapshotID,
            storagePath: item.storagePath, generatedAt: endedAt, status: .queued
        )

        XCTAssertEqual(item.idempotencyKey, status.idempotencyKey)
        XCTAssertEqual(item.snapshotID, status.snapshotID)
        XCTAssertEqual(item.storagePath, status.storagePath)
        XCTAssertEqual(item.trigger, "auto_completed_sealed_archive:completion")
        XCTAssertEqual(item.sourceDeviceID, "phone")
    }

    func testRecoveredWorkPreservesSavedCheckpointAndOriginalCreationTime() {
        let generatedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let recoveredAt = generatedAt.addingTimeInterval(300)
        let record = SnapshotUploadStatusRecord(
            snapshotID: UUID(), organizationID: UUID(), propertyID: UUID(), sessionID: UUID(),
            snapshotKind: "completed", trigger: "auto_completed_sealed_archive:completion",
            triggerSource: "completion", idempotencyKey: "saved-checkpoint",
            storagePath: "orgs/test/snapshot.json", generatedAt: generatedAt, status: .queued
        )
        let item = SessionSnapshotUploadRetryItemFactory.fromStatusRecord(
            record, archivePath: "/recovered.zip", storageBucket: "snapshots",
            sourceDeviceID: "origin-phone", recoveredAt: recoveredAt
        )

        XCTAssertEqual(item.snapshotID, record.snapshotID)
        XCTAssertEqual(item.organizationID, record.organizationID)
        XCTAssertEqual(item.propertyID, record.propertyID)
        XCTAssertEqual(item.sessionID, record.sessionID)
        XCTAssertEqual(item.idempotencyKey, "saved-checkpoint")
        XCTAssertEqual(item.storagePath, record.storagePath)
        XCTAssertEqual(item.createdAt, generatedAt)
        XCTAssertEqual(item.updatedAt, recoveredAt)
        XCTAssertEqual(item.sourceDeviceID, "origin-phone")
    }
}
