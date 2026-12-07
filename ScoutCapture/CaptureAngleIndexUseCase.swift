import Foundation

protocol CaptureAngleMetadataReading {
    func cameraLocalSessions(propertyID: UUID) -> [Session]
    func cameraSessionMetadata(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata
}

struct CaptureAngleIndexUseCase {
    let reader: any CaptureAngleMetadataReading

    func nextIndex(
        propertyID: UUID,
        building: String,
        elevation: String,
        detailType: String,
        excludingShotID: UUID
    ) -> Int {
        let normalizedElevation = CanonicalElevation.normalize(elevation) ?? elevation
        let normalizedBuilding = building.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let normalizedDetailType = detailType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var claimedAngles = Set<Int>()

        for session in reader.cameraLocalSessions(propertyID: propertyID) {
            guard let metadata = try? reader.cameraSessionMetadata(
                propertyID: propertyID, sessionID: session.id
            ) else { continue }
            for shot in metadata.shots {
                if shot.shotID == excludingShotID { continue }
                if !shot.isActiveForDefaultWorkflows { continue }
                if shot.building.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() != normalizedBuilding { continue }
                if (CanonicalElevation.normalize(shot.elevation) ?? shot.elevation) != normalizedElevation { continue }
                if shot.detailType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() != normalizedDetailType { continue }
                claimedAngles.insert(max(1, shot.angleIndex))
            }
        }
        var nextAngle = 1
        while claimedAngles.contains(nextAngle) { nextAngle += 1 }
        return nextAngle
    }
}
