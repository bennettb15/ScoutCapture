import Foundation
import XCTest
@testable import ScoutCapture

private final class RetryReconcileWorkStore: SnapshotUploadWorkStoring {
    private(set) var removedIDs: [UUID] = []
    private(set) var updatedItems: [SnapshotUploadRetryWorkItem] = []

    func fetchSessionSnapshotUploadRetryWorkItems(downloadTimeout: TimeInterval) throws -> [SnapshotUploadRetryWorkItem] { [] }
    func upsertSessionSnapshotUploadRetryWorkItem(_ item: SnapshotUploadRetryWorkItem) throws -> SnapshotUploadRetryWorkItem { item }
    func updateSessionSnapshotUploadRetryWorkItem(_ item: SnapshotUploadRetryWorkItem) throws -> SnapshotUploadRetryWorkItem {
        updatedItems.append(item)
        return item
    }
    func removeSessionSnapshotUploadRetryWorkItem(id: UUID) throws { removedIDs.append(id) }
    func fetchSessionSnapshotUploadStatusRecords(downloadTimeout: TimeInterval) throws -> [SnapshotUploadStatusRecord] { [] }
    func upsertSessionSnapshotUploadStatusRecord(_ record: SnapshotUploadStatusRecord) throws -> SnapshotUploadStatusRecord { record }
}

final class SessionSnapshotUploadRetryWorkReconcilerTests: XCTestCase {
    private func item(status: SnapshotUploadRetryWorkItem.Status) -> SnapshotUploadRetryWorkItem {
        SnapshotUploadRetryWorkItem(
            snapshotID: UUID(), organizationID: UUID(), propertyID: UUID(), sessionID: UUID(),
            snapshotKind: "completed", trigger: "test", triggerSource: "test",
            archivePath: "/archive", storageBucket: "snapshots", storagePath: "path",
            generatedAt: Date(timeIntervalSinceReferenceDate: 100), sourceDeviceID: "device",
            idempotencyKey: UUID().uuidString, status: status
        )
    }

    func testSupersededUploadIsRemovedBeforeInFlightNormalization() {
        let superseded = item(status: .inFlight)
        let interrupted = item(status: .inFlight)
        let pending = item(status: .pending)
        let uploaded = SnapshotUploadStatusRecord(
            snapshotID: superseded.snapshotID, organizationID: superseded.organizationID,
            propertyID: superseded.propertyID, sessionID: superseded.sessionID,
            snapshotKind: "completed", trigger: "test", triggerSource: "test",
            idempotencyKey: superseded.idempotencyKey, storagePath: superseded.storagePath,
            generatedAt: superseded.generatedAt, status: .uploaded
        )
        let now = Date(timeIntervalSinceReferenceDate: 1_000)
        let store = RetryReconcileWorkStore()

        let result = SessionSnapshotUploadRetryWorkReconciler(workStore: store).reconcile(
            items: [superseded, interrupted, pending], statusRecords: [uploaded], now: now
        )

        XCTAssertEqual(store.removedIDs, [superseded.id])
        XCTAssertEqual(store.updatedItems.map(\.id), [interrupted.id])
        XCTAssertEqual(result.normalizedInFlight.map(\.id), [interrupted.id])
        XCTAssertEqual(result.normalizedInFlight.first?.status, .pending)
        XCTAssertEqual(result.normalizedInFlight.first?.updatedAt, now)
    }
}
