import Foundation

struct GalleryIssueDeletionResult {
    let observations: [Observation]
    let deletedObservationIDs: Set<UUID>
}

enum GalleryIssueDeletionPolicy {
    static func updatedObservations(
        _ source: [Observation],
        deletedImageIDs: Set<String>,
        deletedShotIDs: Set<UUID>,
        isBaselineSession: Bool,
        currentSessionID: UUID?,
        baselineGuidedKeys: Set<String>,
        baselineFlaggedKeys: Set<String>
    ) -> GalleryIssueDeletionResult? {
        var observations = source
        var didChange = false
        var deletedObservationIDs = Set<UUID>()
        if isBaselineSession {
            observations.removeAll { observation in
                guard observation.sessionID == currentSessionID else { return false }
                let shouldDelete = observation.shots.contains { shot in
                    let id = shot.imageLocalIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    return deletedImageIDs.contains(id) || deletedShotIDs.contains(shot.id)
                }
                if shouldDelete { deletedObservationIDs.insert(observation.id) }
                return shouldDelete
            }
            didChange = !deletedObservationIDs.isEmpty
        } else {
            var toRemoveObservationIDs = Set<UUID>()
            for idx in observations.indices {
                let removedShotIDs = Set(observations[idx].shots.compactMap { shot -> UUID? in
                    let id = shot.imageLocalIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    return deletedImageIDs.contains(id) || deletedShotIDs.contains(shot.id) ? shot.id : nil
                })
                guard !removedShotIDs.isEmpty else { continue }
                let removedLinked = observations[idx].linkedShotID.map { removedShotIDs.contains($0) } ?? false
                let beforeCount = observations[idx].shots.count
                observations[idx].shots.removeAll { shot in
                    let id = shot.imageLocalIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    return deletedImageIDs.contains(id) || deletedShotIDs.contains(shot.id)
                }
                if observations[idx].shots.count != beforeCount {
                    observations[idx].updateHistory.removeAll { entry in
                        guard let shotID = entry.shotID else { return false }
                        return removedShotIDs.contains(shotID)
                    }
                    didChange = true
                    if let linked = observations[idx].linkedShotID,
                       !observations[idx].shots.contains(where: { $0.id == linked }) {
                        observations[idx].linkedShotID = observations[idx].shots.last?.id
                    }
                    let wasCurrentSessionFlagUpdate = observations[idx].updatedInSessionID == currentSessionID
                        || observations[idx].resolvedInSessionID == currentSessionID
                    let key = GalleryChecklistKey.make(
                        building: observations[idx].building,
                        elevation: observations[idx].targetElevation,
                        detailType: observations[idx].detailType,
                        angleIndex: 1
                    )
                    let isExistingTemplateItem = key.map {
                        baselineFlaggedKeys.contains($0) || baselineGuidedKeys.contains($0)
                    } ?? false
                    let isNewThisSessionItem = observations[idx].sessionID == currentSessionID
                        && !isExistingTemplateItem
                    if isNewThisSessionItem {
                        toRemoveObservationIDs.insert(observations[idx].id)
                        continue
                    }
                    if observations[idx].status != .resolutionRequired
                        && (removedLinked || wasCurrentSessionFlagUpdate) {
                        observations[idx].status = .active
                        observations[idx].resolvedInSessionID = nil
                        observations[idx].updatedInSessionID = nil
                        observations[idx].resolutionPhotoRef = nil
                        observations[idx].resolutionStatement = nil
                    }
                }
            }
            if !toRemoveObservationIDs.isEmpty {
                deletedObservationIDs.formUnion(toRemoveObservationIDs)
                observations.removeAll { toRemoveObservationIDs.contains($0.id) }
            }
        }
        guard didChange else { return nil }
        return GalleryIssueDeletionResult(
            observations: observations,
            deletedObservationIDs: deletedObservationIDs
        )
    }
}
