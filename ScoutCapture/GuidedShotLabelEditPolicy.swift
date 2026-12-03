import Foundation

enum GuidedShotLabelEditPolicy {
    static func update(
        _ guidedShot: GuidedShot,
        detailLabel: String,
        sessionID: UUID,
        now: Date = Date()
    ) -> GuidedShot? {
        let trimmed = detailLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        var updated = guidedShot
        updated.detailType = trimmed
        let recomputed = CaptureContextLabel.concise(
            building: updated.building,
            elevation: updated.targetElevation,
            detailType: trimmed
        )
        updated.title = recomputed.isEmpty ? trimmed : recomputed
        updated.labelEditedAt = now
        updated.labelEditedInSessionID = sessionID
        return updated
    }
}
