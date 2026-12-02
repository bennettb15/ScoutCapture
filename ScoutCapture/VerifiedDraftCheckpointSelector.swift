import Foundation

/// Finds the first cloud-complete draft checkpoint for an explicit device move.
protocol VerifiedDraftCheckpointSelecting {
    func select(
        from rows: [DraftCheckpointRow],
        organizationID: UUID,
        propertyID: UUID,
        sessionID: UUID,
        actorID: UUID
    ) -> DraftCheckpointRow?
}

struct VerifiedDraftCheckpointSelector: VerifiedDraftCheckpointSelecting {
    func select(
        from rows: [DraftCheckpointRow],
        organizationID: UUID,
        propertyID: UUID,
        sessionID: UUID,
        actorID: UUID
    ) -> DraftCheckpointRow? {
        rows.first { row in
            row.orgID == organizationID && row.propertyID == propertyID &&
                row.sessionID == sessionID && row.snapshotKind == "draft" &&
                row.sessionStatus == "draft" && !row.isSealed &&
                row.createdBy == actorID && row.shotCount >= 0 &&
                row.mediaManifestCount == row.shotCount &&
                row.supabaseStorageMetadataCount == row.shotCount &&
                row.missingLocalOriginalsCount == 0
        }
    }
}
