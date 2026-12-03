import Foundation
import XCTest
@testable import ScoutCapture

private final class SnapshotStatusTestWorkStore: SnapshotUploadWorkStoring {
    var records: [SnapshotUploadStatusRecord] = []
    var retryItems: [SnapshotUploadRetryWorkItem] = []
    var failRecords = false
    var failRetries = false
    private(set) var timeouts: [TimeInterval] = []

    func fetchSessionSnapshotUploadRetryWorkItems(downloadTimeout: TimeInterval) throws -> [SnapshotUploadRetryWorkItem] {
        timeouts.append(downloadTimeout)
        if failRetries { throw NSError(domain: "SnapshotStatusTest", code: 1) }
        return retryItems
    }
    func upsertSessionSnapshotUploadRetryWorkItem(_ item: SnapshotUploadRetryWorkItem) throws -> SnapshotUploadRetryWorkItem { item }
    func updateSessionSnapshotUploadRetryWorkItem(_ item: SnapshotUploadRetryWorkItem) throws -> SnapshotUploadRetryWorkItem { item }
    func removeSessionSnapshotUploadRetryWorkItem(id: UUID) throws {}
    func fetchSessionSnapshotUploadStatusRecords(downloadTimeout: TimeInterval) throws -> [SnapshotUploadStatusRecord] {
        timeouts.append(downloadTimeout)
        if failRecords { throw NSError(domain: "SnapshotStatusTest", code: 2) }
        return records
    }
    func upsertSessionSnapshotUploadStatusRecord(_ record: SnapshotUploadStatusRecord) throws -> SnapshotUploadStatusRecord { record }
}

final class SnapshotCloudStatusReadUseCaseTests: XCTestCase {
    private func record(propertyID: UUID, sessionID: UUID) -> SnapshotUploadStatusRecord {
        SnapshotUploadStatusRecord(
            snapshotID: UUID(), organizationID: UUID(), propertyID: propertyID, sessionID: sessionID,
            snapshotKind: "completed", trigger: "test", triggerSource: "test", idempotencyKey: "test",
            storagePath: "snapshots/test.json", generatedAt: Date(timeIntervalSince1970: 1_700_000_000),
            status: .uploaded
        )
    }

    func testLoadsBothStatusMapsThroughInjectedStore() {
        let propertyID = UUID(), sessionID = UUID()
        let store = SnapshotStatusTestWorkStore()
        store.records = [record(propertyID: propertyID, sessionID: sessionID)]

        let result = SnapshotCloudStatusReadUseCase(workStore: store).load(downloadTimeout: 0.4)

        XCTAssertEqual(result.bySessionID[sessionID]?.state, .uploaded)
        XCTAssertEqual(result.byPropertyID[propertyID]?.sessionID, sessionID)
        XCTAssertEqual(store.timeouts, [0.4, 0.4])
    }

    func testOneUnavailableSourceDoesNotDiscardTheOther() {
        let propertyID = UUID(), sessionID = UUID()
        let store = SnapshotStatusTestWorkStore()
        store.records = [record(propertyID: propertyID, sessionID: sessionID)]
        store.failRetries = true
        XCTAssertEqual(SnapshotCloudStatusReadUseCase(workStore: store)
            .load(downloadTimeout: 0.2).bySessionID[sessionID]?.state, .uploaded)

        store.failRetries = false
        store.failRecords = true
        XCTAssertTrue(SnapshotCloudStatusReadUseCase(workStore: store)
            .load(downloadTimeout: 0.2).bySessionID.isEmpty)
    }
}
