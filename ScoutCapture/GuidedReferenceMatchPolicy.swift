import Foundation

struct GuidedReferenceMatchPolicy {
    func key(for guidedShot: GuidedShot) -> String {
        ShotMetadata.makeShotKey(
            building: guidedShot.building ?? "",
            elevation: guidedShot.targetElevation ?? "",
            detailType: guidedShot.detailType ?? "",
            angleIndex: max(1, guidedShot.angleIndex ?? 1)
        )
    }

    func matches(_ shot: ShotMetadata, guidedShot: GuidedShot, guidedKey: String) -> Bool {
        guard shot.isGuided else { return false }
        if shot.shotKey.caseInsensitiveCompare(guidedKey) == .orderedSame {
            return true
        }
        let guidedBuilding = (guidedShot.building ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let guidedElevation = CanonicalElevation.normalize(guidedShot.targetElevation) ?? (guidedShot.targetElevation ?? "")
        let guidedDetail = (guidedShot.detailType ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let guidedAngle = max(1, guidedShot.angleIndex ?? 1)
        return shot.building.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == guidedBuilding &&
            (CanonicalElevation.normalize(shot.elevation) ?? shot.elevation) == guidedElevation &&
            shot.detailType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == guidedDetail &&
            shot.angleIndex == guidedAngle
    }

    func matches(_ snapshot: GuidedShot, guidedShot: GuidedShot, guidedKey: String) -> Bool {
        if snapshot.id == guidedShot.id {
            return true
        }
        if key(for: snapshot).caseInsensitiveCompare(guidedKey) == .orderedSame {
            return true
        }
        let snapshotBuilding = (snapshot.building ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let snapshotElevation = CanonicalElevation.normalize(snapshot.targetElevation) ?? (snapshot.targetElevation ?? "")
        let snapshotDetail = (snapshot.detailType ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let snapshotAngle = max(1, snapshot.angleIndex ?? 1)
        let guidedBuilding = (guidedShot.building ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let guidedElevation = CanonicalElevation.normalize(guidedShot.targetElevation) ?? (guidedShot.targetElevation ?? "")
        let guidedDetail = (guidedShot.detailType ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let guidedAngle = max(1, guidedShot.angleIndex ?? 1)
        return snapshotBuilding == guidedBuilding &&
            snapshotElevation == guidedElevation &&
            snapshotDetail == guidedDetail &&
            snapshotAngle == guidedAngle
    }
}
