import Foundation

struct GuidedNewAngleResult {
    let rows: [GuidedShot]
    let created: GuidedShot
}

struct GuidedNewAngleUseCase {
    let store: any GuidedSkipStore

    func create(
        propertyID: UUID,
        sessionID: UUID?,
        shot: Shot,
        building: String,
        elevation: String,
        detailType: String,
        preferredAngleIndex: Int?
    ) throws -> GuidedNewAngleResult? {
        let building = building.trimmingCharacters(in: .whitespacesAndNewlines)
        let elevation = elevation.trimmingCharacters(in: .whitespacesAndNewlines)
        let detailType = detailType.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !building.isEmpty, !elevation.isEmpty, !detailType.isEmpty else { return nil }

        var rows = try store.cameraGuidedShots(propertyID: propertyID)
        let matching = rows.filter {
            GuidedAnglePolicy.normalizePart($0.building) == GuidedAnglePolicy.normalizePart(building)
                && GuidedAnglePolicy.normalizePart($0.targetElevation) == GuidedAnglePolicy.normalizePart(elevation)
                && GuidedAnglePolicy.normalizePart($0.detailType) == GuidedAnglePolicy.normalizePart(detailType)
        }
        let nextAngle = max(
            1,
            preferredAngleIndex ?? ((matching.map { max(1, $0.angleIndex ?? 1) }.max() ?? 0) + 1)
        )
        let created = GuidedShot(
            title: CaptureContextLabel.concise(
                building: building, elevation: elevation, detailType: detailType
            ),
            building: building,
            targetElevation: elevation,
            detailType: detailType,
            angleIndex: nextAngle,
            referenceImageLocalIdentifier: nil,
            referenceImagePath: nil,
            shot: shot,
            isCompleted: true
        )
        rows.append(created)
        let saved = try GuidedChecklistPersistenceUseCase(store: store).saveNormalized(
            rows, propertyID: propertyID, activeSessionID: sessionID
        )
        return GuidedNewAngleResult(rows: saved, created: created)
    }
}
