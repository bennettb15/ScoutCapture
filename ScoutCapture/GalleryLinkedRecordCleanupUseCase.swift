import Foundation

protocol GalleryLinkedRecordStore: GalleryBaselineGuidedReading, CapturedIssueObservationReading {
    func cameraSaveGuidedShots(_ shots: [GuidedShot], propertyID: UUID) throws
    func galleryDeleteObservation(id: UUID, propertyID: UUID) throws
    func galleryUpdateObservation(_ observation: Observation) throws -> Observation
}

struct GalleryLinkedRecordCleanupUseCase {
    let store: any GalleryLinkedRecordStore

    func cleanup(
        propertyID: UUID,
        localIdentifiers: [String],
        isBaselineSession: Bool,
        currentSessionID: UUID?,
        baselineSessionID: UUID?
    ) {
        let normalized = Set(localIdentifiers.map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines)
        }.filter { !$0.isEmpty })
        guard !normalized.isEmpty else { return }
        let deletedShotIDs = Set(normalized.compactMap { path -> UUID? in
            let stem = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
            return UUID(uuidString: stem)
        })
        let baselineGuidedKeys = GalleryBaselineGuidedKeysUseCase(reader: store).keys(
            propertyID: propertyID, baselineSessionID: baselineSessionID
        )
        let baselineFlaggedKeys = GalleryBaselineFlaggedKeysUseCase(reader: store).keys(
            propertyID: propertyID, baselineSessionID: baselineSessionID
        )

        if let guided = try? store.cameraGuidedShots(propertyID: propertyID),
           let updated = GalleryGuidedDeletionPolicy.updatedRows(
               guided,
               deletedImageIDs: normalized,
               deletedShotIDs: deletedShotIDs,
               isBaselineSession: isBaselineSession,
               baselineKeys: baselineGuidedKeys
           ) {
            try? store.cameraSaveGuidedShots(updated, propertyID: propertyID)
        }

        if let observations = try? store.cameraObservations(propertyID: propertyID),
           let result = GalleryIssueDeletionPolicy.updatedObservations(
               observations,
               deletedImageIDs: normalized,
               deletedShotIDs: deletedShotIDs,
               isBaselineSession: isBaselineSession,
               currentSessionID: currentSessionID,
               baselineGuidedKeys: baselineGuidedKeys,
               baselineFlaggedKeys: baselineFlaggedKeys
           ) {
            for id in result.deletedObservationIDs {
                try? store.galleryDeleteObservation(id: id, propertyID: propertyID)
            }
            for observation in result.observations {
                _ = try? store.galleryUpdateObservation(observation)
            }
        }
    }
}
