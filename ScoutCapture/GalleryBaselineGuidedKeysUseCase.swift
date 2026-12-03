import Foundation

protocol GalleryBaselineGuidedReading {
    func cameraLocalSessions(propertyID: UUID) -> [Session]
    func cameraGuidedShots(propertyID: UUID) throws -> [GuidedShot]
}

struct GalleryBaselineGuidedKeysUseCase {
    let reader: any GalleryBaselineGuidedReading

    func keys(propertyID: UUID, baselineSessionID: UUID?) -> Set<String> {
        guard let baselineSessionID else { return [] }
        let baselineSession = reader.cameraLocalSessions(propertyID: propertyID)
            .first { $0.id == baselineSessionID }
        let start = baselineSession?.startedAt ?? .distantPast
        let end = baselineSession?.endedAt ?? .distantFuture
        let guided = (try? reader.cameraGuidedShots(propertyID: propertyID)) ?? []
        return Set(guided.compactMap { item in
            guard let key = GalleryChecklistKey.make(
                building: item.building,
                elevation: item.targetElevation,
                detailType: item.detailType,
                angleIndex: item.angleIndex
            ) else { return nil }
            let hasReference = !(item.referenceImagePath?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
                || !(item.referenceImageLocalIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
            let capturedInBaseline = (item.shot?.capturedAt ?? .distantPast) >= start
                && (item.shot?.capturedAt ?? .distantPast) <= end
            return hasReference || capturedInBaseline ? key : nil
        })
    }
}
