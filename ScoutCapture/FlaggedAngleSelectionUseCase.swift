import Foundation

protocol FlaggedAngleMetadataReading {
    func cameraLocalSessions(propertyID: UUID) -> [Session]
    func cameraSessionMetadata(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata
}

struct FlaggedAngleSelectionUseCase {
    let reader: any FlaggedAngleMetadataReading

    func nextAvailableAngle(
        propertyID: UUID,
        currentSessionID: UUID?,
        building: String,
        elevation: String,
        detailType: String,
        excludingShotID: UUID?
    ) -> Int {
        let sessions = reader.cameraLocalSessions(propertyID: propertyID)
            .sorted { lhs, rhs in
                if lhs.startedAt == rhs.startedAt {
                    return lhs.id.uuidString < rhs.id.uuidString
                }
                return lhs.startedAt > rhs.startedAt
            }
        let sessionIDs: [UUID]
        if let currentSessionID {
            sessionIDs = [currentSessionID] + sessions.map(\.id).filter { $0 != currentSessionID }
        } else {
            sessionIDs = sessions.map(\.id)
        }
        let candidates = sessionIDs.flatMap { id in
            ((try? reader.cameraSessionMetadata(propertyID: propertyID, sessionID: id))?.shots ?? [])
                .map(FlaggedAnglePolicy.Candidate.init)
        }
        return FlaggedAnglePolicy.nextAvailableAngle(
            among: candidates,
            building: building,
            elevation: elevation,
            detailType: detailType,
            excludingShotID: excludingShotID
        )
    }
}
