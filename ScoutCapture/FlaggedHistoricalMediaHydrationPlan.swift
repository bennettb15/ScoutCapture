import Foundation

struct FlaggedHistoricalMediaCandidate {
    let sessionID: UUID
    let shotID: UUID
    let path: String?
    let exists: Bool
    let relativePath: String
}

struct FlaggedHistoricalMediaHydrationPlan {
    func request(
        propertyID: UUID,
        candidates: [FlaggedHistoricalMediaCandidate],
        attemptedRequestKeys: Set<String>
    ) -> FastLaneMediaRestoreRequest? {
        for candidate in candidates {
            guard let path = candidate.path?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !path.isEmpty, !candidate.exists else {
                continue
            }
            let key = MediaHydrationRequestIdentity().key(
                sessionID: candidate.sessionID, shotID: candidate.shotID
            )
            guard !attemptedRequestKeys.contains(key) else { continue }
            return FastLaneMediaRestoreRequest(
                propertyID: propertyID,
                sessionID: candidate.sessionID,
                shotID: candidate.shotID,
                relativePathOverride: candidate.relativePath.isEmpty ? nil : candidate.relativePath
            )
        }
        return nil
    }
}
