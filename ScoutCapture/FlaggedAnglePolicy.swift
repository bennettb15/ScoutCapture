import Foundation

enum FlaggedAnglePolicy {
    struct Candidate {
        let shotID: UUID
        let building: String
        let elevation: String
        let detailType: String
        let angleIndex: Int

        init(shot: ShotMetadata) {
            shotID = shot.shotID
            building = shot.building
            elevation = shot.elevation
            detailType = shot.detailType
            angleIndex = shot.angleIndex
        }

        init(shotID: UUID, building: String, elevation: String, detailType: String, angleIndex: Int) {
            self.shotID = shotID
            self.building = building
            self.elevation = elevation
            self.detailType = detailType
            self.angleIndex = angleIndex
        }
    }

    static func nextAvailableAngle(
        among candidates: [Candidate],
        building: String,
        elevation: String,
        detailType: String,
        excludingShotID: UUID?
    ) -> Int {
        let normalizedElevation = CanonicalElevation.normalize(elevation) ?? elevation
        let trimmedBuilding = building.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedDetailType = detailType.trimmingCharacters(in: .whitespacesAndNewlines)
        let usedAngles = Set(candidates.compactMap { shot -> Int? in
            guard shot.shotID != excludingShotID else { return nil }
            guard shot.building.caseInsensitiveCompare(trimmedBuilding) == .orderedSame else { return nil }
            guard (CanonicalElevation.normalize(shot.elevation) ?? shot.elevation) == normalizedElevation else { return nil }
            guard shot.detailType.caseInsensitiveCompare(trimmedDetailType) == .orderedSame else { return nil }
            return max(1, shot.angleIndex)
        })

        var nextAngle = 1
        while usedAngles.contains(nextAngle) {
            nextAngle += 1
        }
        return nextAngle
    }
}
