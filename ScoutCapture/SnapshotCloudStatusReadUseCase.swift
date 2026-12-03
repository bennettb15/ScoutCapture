import Foundation

/// Reads persisted snapshot work and produces the status maps consumed by the UI coordinator.
struct SnapshotCloudStatusReadUseCase {
    struct Result {
        let bySessionID: [UUID: SnapshotCloudStatus]
        let byPropertyID: [UUID: SnapshotCloudStatus]
    }

    let workStore: any SnapshotUploadWorkStoring

    func load(downloadTimeout: TimeInterval) -> Result {
        let records = (try? workStore.fetchSessionSnapshotUploadStatusRecords(
            downloadTimeout: downloadTimeout
        )) ?? []
        let retryItems = (try? workStore.fetchSessionSnapshotUploadRetryWorkItems(
            downloadTimeout: downloadTimeout
        )) ?? []
        let bySessionID = SnapshotCloudStatusProjector.makeSessionSnapshotCloudStatusBySessionID(
            records: records, retryItems: retryItems
        )
        let byPropertyID = SnapshotCloudStatusProjector.makePropertyRowSnapshotCloudStatusByPropertyID(
            statuses: Array(bySessionID.values)
        )
        return Result(bySessionID: bySessionID, byPropertyID: byPropertyID)
    }
}
