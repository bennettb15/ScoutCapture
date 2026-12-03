import Foundation

// Guided angle numbering is capture behavior, not presentation state.
enum GuidedAnglePolicy {
    static func normalizePart(_ value: String?) -> String {
        value?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
    }

    static func nextAvailableAngle(
        in guidedShots: [GuidedShot],
        building: String,
        elevation: String,
        detailType: String,
        excludingGuidedShotID: UUID?
    ) -> Int {
        let normalizedBuilding = normalizePart(building)
        let normalizedElevation = normalizePart(CanonicalElevation.normalize(elevation) ?? elevation)
        let normalizedDetailType = normalizePart(detailType)
        let usedAngles = Set(guidedShots.compactMap { item -> Int? in
            guard item.id != excludingGuidedShotID else { return nil }
            guard item.status != .retired, !item.isRetired else { return nil }
            guard normalizePart(item.building) == normalizedBuilding else { return nil }
            guard normalizePart(CanonicalElevation.normalize(item.targetElevation) ?? item.targetElevation) == normalizedElevation else { return nil }
            guard normalizePart(item.detailType) == normalizedDetailType else { return nil }
            return max(1, item.angleIndex ?? 1)
        })

        var nextAngle = 1
        while usedAngles.contains(nextAngle) {
            nextAngle += 1
        }
        return nextAngle
    }

    static func normalizedWithStableAngles(_ guidedShots: [GuidedShot]) -> [GuidedShot] {
        var normalized = guidedShots
        let groupedIndices = Dictionary(grouping: normalized.indices) { index in
            let item = normalized[index]
            return [
                normalizePart(item.building),
                normalizePart(CanonicalElevation.normalize(item.targetElevation) ?? item.targetElevation),
                normalizePart(item.detailType)
            ].joined(separator: "|")
        }

        for indices in groupedIndices.values {
            guard !indices.isEmpty else { continue }
            let orderedIndices = indices.sorted { lhs, rhs in
                let left = normalized[lhs]
                let right = normalized[rhs]
                let leftAngle = max(0, left.angleIndex ?? 0)
                let rightAngle = max(0, right.angleIndex ?? 0)
                if leftAngle != rightAngle { return leftAngle < rightAngle }
                let leftCapturedAt = left.shot?.capturedAt ?? .distantPast
                let rightCapturedAt = right.shot?.capturedAt ?? .distantPast
                if leftCapturedAt != rightCapturedAt { return leftCapturedAt < rightCapturedAt }
                return left.id.uuidString < right.id.uuidString
            }

            var usedAngles = Set<Int>()
            var nextAngle = 1
            for index in orderedIndices {
                let currentAngle = normalized[index].angleIndex ?? 0
                let assignedAngle: Int
                if currentAngle > 0 && !usedAngles.contains(currentAngle) {
                    assignedAngle = currentAngle
                } else {
                    while usedAngles.contains(nextAngle) {
                        nextAngle += 1
                    }
                    assignedAngle = nextAngle
                }
                normalized[index].angleIndex = assignedAngle
                usedAngles.insert(assignedAngle)
            }
        }
        return normalized
    }
}
