import Foundation

/// Cleans persisted retry work before replay, preserving the app's status publication at the caller.
struct SessionSnapshotUploadRetryWorkReconciler {
    struct Result {
        let normalizedInFlight: [SnapshotUploadRetryWorkItem]
    }

    let workStore: any SnapshotUploadWorkStoring

    func reconcile(
        items: [SnapshotUploadRetryWorkItem],
        statusRecords: [SnapshotUploadStatusRecord],
        now: Date
    ) -> Result {
        let superseded = items.filter {
            SnapshotCloudStatusProjector.sessionSnapshotRetryItem(
                $0, isSupersededByUploadedStatusRecords: statusRecords
            )
        }
        for item in superseded {
            try? workStore.removeSessionSnapshotUploadRetryWorkItem(id: item.id)
        }
        let supersededIDs = Set(superseded.map(\.id))
        let normalized = items.filter { item in
            !supersededIDs.contains(item.id) && item.status == .inFlight
        }.map { item in
            var pending = item
            pending.status = .pending
            pending.updatedAt = now
            try? workStore.updateSessionSnapshotUploadRetryWorkItem(pending)
            return pending
        }
        return Result(normalizedInFlight: normalized)
    }
}
