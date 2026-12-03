import Foundation

struct CapturedShotLocationPolicy {
    var building: String
    var elevation: String
    var detailType: String
    var angleIndex: Int
    var isGuided: Bool
    private(set) var hasLockedAngleIndex: Bool

    init(
        selectedBuilding: String,
        selectedElevation: String,
        selectedDetailType: String,
        isGuidedHint: Bool,
        reservedAngleIndex: Int?
    ) {
        building = selectedBuilding.trimmingCharacters(in: .whitespacesAndNewlines)
        elevation = CanonicalElevation.normalize(selectedElevation) ?? selectedElevation
        detailType = selectedDetailType.trimmingCharacters(in: .whitespacesAndNewlines)
        angleIndex = max(1, reservedAngleIndex ?? 1)
        isGuided = isGuidedHint
        hasLockedAngleIndex = reservedAngleIndex != nil
    }

    mutating func applyRetake(
        building: String,
        elevation: String,
        detailType: String,
        angleIndex: Int
    ) {
        self.building = building
        self.elevation = elevation
        self.detailType = detailType
        self.angleIndex = max(1, angleIndex)
        hasLockedAngleIndex = true
    }

    mutating func applyGuided(_ guided: GuidedShot?) {
        guard !hasLockedAngleIndex, let guided else { return }
        let guidedBuilding = guided.building?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let guidedElevation = CanonicalElevation.normalize(guided.targetElevation) ?? ""
        let guidedDetail = guided.detailType?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !guidedBuilding.isEmpty { building = guidedBuilding }
        if !guidedElevation.isEmpty { elevation = guidedElevation }
        if !guidedDetail.isEmpty { detailType = guidedDetail }
        angleIndex = max(1, guided.angleIndex ?? 1)
        hasLockedAngleIndex = true
        isGuided = true
    }

    mutating func applyObservation(_ observation: Observation, persistedIssueAngle: Int?) {
        let observedBuilding = observation.building?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let observedElevation = CanonicalElevation.normalize(observation.targetElevation) ?? ""
        let observedDetail = observation.detailType?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !observedBuilding.isEmpty { building = observedBuilding }
        if !observedElevation.isEmpty { elevation = observedElevation }
        if !observedDetail.isEmpty { detailType = observedDetail }
        if !hasLockedAngleIndex, let persistedIssueAngle {
            angleIndex = max(1, persistedIssueAngle)
            hasLockedAngleIndex = true
        }
    }

    mutating func setReservedAngle(_ value: Int) {
        angleIndex = value
    }
}
