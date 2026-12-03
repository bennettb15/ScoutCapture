import Foundation

protocol ShotLocationMetadataStoring {
    func cameraLocalSessions(propertyID: UUID) -> [Session]
    func cameraSessionMetadata(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata
    func cameraSaveSessionMetadata(propertyID: UUID, sessionID: UUID, metadata: SessionMetadata) throws
    func scheduleShotLocationWrite(propertyID: UUID, sessionID: UUID, shotID: UUID)
}

struct ShotLocationReclassificationUseCase {
    let store: any ShotLocationMetadataStoring

    @discardableResult
    func apply(
        propertyID: UUID,
        shotID: UUID,
        building: String,
        elevation: String,
        detailType: String,
        angleIndex: Int,
        isGuided: Bool?,
        issueID: UUID?,
        issueStatus: String?,
        captureKind: String?
    ) -> Int {
        var updatedSessions = 0
        for session in store.cameraLocalSessions(propertyID: propertyID) {
            guard var metadata = try? store.cameraSessionMetadata(propertyID: propertyID, sessionID: session.id),
                  let index = metadata.shots.firstIndex(where: { $0.shotID == shotID }) else { continue }

            ShotLocationReclassification.apply(
                to: &metadata.shots[index],
                building: building,
                elevation: elevation,
                detailType: detailType,
                angleIndex: angleIndex,
                isGuided: isGuided,
                issueID: issueID,
                issueStatus: issueStatus,
                captureKind: captureKind
            )
            // Preserve the current best-effort local save and sync scheduling.
            try? store.cameraSaveSessionMetadata(
                propertyID: propertyID,
                sessionID: session.id,
                metadata: metadata
            )
            store.scheduleShotLocationWrite(
                propertyID: propertyID, sessionID: session.id, shotID: shotID
            )
            updatedSessions += 1
        }
        return updatedSessions
    }
}

extension AppState: ShotLocationMetadataStoring {
    func scheduleShotLocationWrite(propertyID: UUID, sessionID: UUID, shotID: UUID) {
        scheduleShotMetadataSupabaseWriteIfNeeded(
            propertyID: propertyID,
            sessionID: sessionID,
            shotID: shotID,
            reason: "location_classification_update"
        )
    }
}
