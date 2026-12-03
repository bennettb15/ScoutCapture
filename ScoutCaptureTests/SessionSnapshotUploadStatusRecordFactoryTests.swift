import Foundation
import XCTest
@testable import ScoutCapture

final class SessionSnapshotUploadStatusRecordFactoryTests: XCTestCase {
    func testQueuedStatusRetainsRetryCheckpointIdentityAndStorageObject() {
        let generatedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let updatedAt = generatedAt.addingTimeInterval(30)
        let item = SnapshotUploadRetryWorkItem(
            snapshotID: UUID(), organizationID: UUID(), propertyID: UUID(), sessionID: UUID(),
            snapshotKind: "completed", trigger: "auto_completed_sealed_archive:test",
            triggerSource: "test", archivePath: "/archive", storageBucket: "snapshots",
            storagePath: "orgs/test/snapshot.json", generatedAt: generatedAt,
            sourceDeviceID: "device", idempotencyKey: "checkpoint"
        )

        let record = SessionSnapshotUploadStatusRecordFactory.fromRetryItem(
            item, status: .queued, updatedAt: updatedAt
        )

        XCTAssertEqual(record.snapshotID, item.snapshotID)
        XCTAssertEqual(record.organizationID, item.organizationID)
        XCTAssertEqual(record.propertyID, item.propertyID)
        XCTAssertEqual(record.sessionID, item.sessionID)
        XCTAssertEqual(record.idempotencyKey, "checkpoint")
        XCTAssertEqual(record.storagePath, item.storagePath)
        XCTAssertEqual(record.status, .queued)
        XCTAssertEqual(record.generatedAt, generatedAt)
        XCTAssertEqual(record.updatedAt, updatedAt)
    }

    func testFastRuntimeStatusKeepsStableSessionIdentityAndVisibleState() {
        let orgID = UUID(), propertyID = UUID(), sessionID = UUID()
        let generatedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let status = SnapshotCloudStatus(
            state: .retryScheduled, snapshotID: UUID(), organizationID: orgID,
            propertyID: propertyID, sessionID: sessionID,
            triggerSource: "fast_lane_complete", reason: "network_unavailable",
            generatedAt: generatedAt, updatedAt: generatedAt.addingTimeInterval(20)
        )

        let record = SessionSnapshotUploadStatusRecordFactory.forFastRuntimeCompletion(
            status, storagePath: "orgs/test/snapshot.json"
        )

        XCTAssertEqual(record.idempotencyKey,
            "fast_lane_report_handoff:\(orgID.uuidString.lowercased()):\(propertyID.uuidString.lowercased()):\(sessionID.uuidString.lowercased())")
        XCTAssertEqual(record.snapshotID, status.snapshotID)
        XCTAssertEqual(record.trigger, "fast_lane_report_handoff")
        XCTAssertEqual(record.triggerSource, "fast_lane_complete")
        XCTAssertEqual(record.storagePath, "orgs/test/snapshot.json")
        XCTAssertEqual(record.status, .retryScheduled)
        XCTAssertEqual(record.reason, "network_unavailable")
        XCTAssertEqual(record.updatedAt, status.updatedAt)
    }

    func testCompletedSessionFailureUsesSameCheckpointIdentityAsQueuedUpload() {
        let generatedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let session = Session(propertyID: UUID(), status: .completed, endedAt: generatedAt, isSealed: true)
        let snapshotID = UUID()
        let record = SessionSnapshotUploadStatusRecordFactory.forCompletedSession(
            session, orgID: UUID(), triggerSource: "completion", snapshotID: snapshotID,
            storagePath: "orgs/test/snapshot.json", generatedAt: generatedAt,
            status: .failed, reason: "archive_snapshot_creation_failed"
        )

        XCTAssertEqual(record.snapshotID, snapshotID)
        XCTAssertEqual(record.idempotencyKey,
            SessionSnapshotCheckpointIdentity.key(session: session, triggerSource: "completion"))
        XCTAssertEqual(record.trigger, "auto_completed_sealed_archive:completion")
        XCTAssertEqual(record.status, .failed)
        XCTAssertEqual(record.reason, "archive_snapshot_creation_failed")
        XCTAssertEqual(record.updatedAt, generatedAt)
    }
}
