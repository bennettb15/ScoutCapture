import Foundation

/// Keeps angle reservations consistent while captures are still being saved locally.
/// The persisted next angle comes from CaptureAngleIndexUseCase.
struct CaptureAngleReservationPolicy {
    static func contextKey(building: String, elevation: String, detailType: String) -> String {
        let normalizedBuilding = building.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let normalizedElevation = (CanonicalElevation.normalize(elevation) ?? elevation)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let normalizedDetailType = detailType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return "\(normalizedBuilding)|\(normalizedElevation)|\(normalizedDetailType)"
    }

    static func reserveNext(
        contextKey: String,
        persistedNext: Int,
        reservations: inout [String: Int]
    ) -> Int {
        let reserved = max((reservations[contextKey] ?? 0) + 1, max(1, persistedNext))
        reservations[contextKey] = reserved
        return reserved
    }

    static func reserveCached(
        contextKey: String,
        cachedContextKey: String,
        cachedNext: Int,
        reservations: inout [String: Int]
    ) -> Int? {
        guard cachedContextKey == contextKey else { return nil }
        let reserved = max(1, (reservations[contextKey] ?? 0) + 1, cachedNext)
        reservations[contextKey] = reserved
        return reserved
    }

    static func recordLocked(
        angle: Int,
        contextKey: String,
        reservations: inout [String: Int]
    ) {
        reservations[contextKey] = max(reservations[contextKey] ?? 0, angle)
    }
}
