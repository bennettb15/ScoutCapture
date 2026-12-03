import Foundation

struct GuidedShotReclassification {
    let shots: [GuidedShot]
    let updatedShot: GuidedShot
    let building: String
    let elevation: String
    let detailType: String
    let angleIndex: Int
}

enum GuidedShotReclassificationPolicy {
    static func reclassify(
        _ guidedShots: [GuidedShot],
        guidedShotID: UUID,
        building: String,
        elevation: String,
        detailType: String,
        sessionID: UUID,
        now: Date = Date()
    ) -> GuidedShotReclassification? {
        let normalizedBuilding = building.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedElevation = (CanonicalElevation.normalize(elevation) ?? elevation)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedDetailType = detailType.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedBuilding.isEmpty,
              !normalizedElevation.isEmpty,
              !normalizedDetailType.isEmpty,
              let index = guidedShots.firstIndex(where: { $0.id == guidedShotID }) else {
            return nil
        }

        let assignedAngle = GuidedAnglePolicy.nextAvailableAngle(
            in: guidedShots,
            building: normalizedBuilding,
            elevation: normalizedElevation,
            detailType: normalizedDetailType,
            excludingGuidedShotID: guidedShotID
        )
        var updated = guidedShots
        updated[index].building = normalizedBuilding
        updated[index].targetElevation = normalizedElevation
        updated[index].detailType = normalizedDetailType
        updated[index].angleIndex = assignedAngle
        updated[index].title = CaptureContextLabel.concise(
            building: normalizedBuilding,
            elevation: normalizedElevation,
            detailType: normalizedDetailType
        )
        updated[index].reassignedAt = now
        updated[index].reassignedInSessionID = sessionID

        return GuidedShotReclassification(
            shots: updated,
            updatedShot: updated[index],
            building: normalizedBuilding,
            elevation: normalizedElevation,
            detailType: normalizedDetailType,
            angleIndex: assignedAngle
        )
    }
}
