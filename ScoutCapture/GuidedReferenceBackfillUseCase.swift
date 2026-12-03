import Foundation

struct GuidedReferenceBackfillUseCase {
    let checklistStore: any GuidedSkipStore
    let photoReader: any OriginalPhotoDataReading
    let referenceImage: GuidedReferenceImageUseCase

    func backfill(propertyID: UUID, sessionID: UUID?) throws -> [GuidedShot]? {
        var rows = try checklistStore.cameraGuidedShots(propertyID: propertyID)
        var didChange = false
        for index in rows.indices {
            let existingPath = rows[index].referenceImagePath?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !existingPath.isEmpty { continue }

            let localID = (rows[index].referenceImageLocalIdentifier
                           ?? rows[index].shot?.imageLocalIdentifier)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !localID.isEmpty,
                  let imageData = photoReader.data(for: localID),
                  let path = referenceImage.save(imageData: imageData, guidedShotID: rows[index].id)
            else { continue }

            rows[index].referenceImagePath = path
            if rows[index].referenceImageLocalIdentifier == nil {
                rows[index].referenceImageLocalIdentifier = localID
            }
            didChange = true
        }
        guard didChange else { return nil }
        return try GuidedChecklistPersistenceUseCase(store: checklistStore).saveNormalized(
            rows, propertyID: propertyID, activeSessionID: sessionID
        )
    }
}
