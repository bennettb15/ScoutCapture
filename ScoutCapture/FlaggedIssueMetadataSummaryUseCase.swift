import Foundation

struct FlaggedIssueMetadataSummaryUseCase {
    let reader: any FlaggedAngleMetadataReading

    func latestAngle(propertyID: UUID, issueID: UUID) -> Int? {
        var best: (updatedAt: Date, angleIndex: Int)?
        for shot in orderedShots(propertyID: propertyID) where shot.issueID == issueID {
            let candidate = (updatedAt: shot.updatedAt, angleIndex: max(1, shot.angleIndex))
            if let current = best {
                if candidate.updatedAt > current.updatedAt { best = candidate }
            } else {
                best = candidate
            }
        }
        return best?.angleIndex
    }

    func latestTrade(propertyID: UUID, issueID: UUID) -> String? {
        var best: (updatedAt: Date, trade: String)?
        for shot in orderedShots(propertyID: propertyID) where shot.issueID == issueID {
            let trade = shot.trade?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !trade.isEmpty else { continue }
            let candidate = (updatedAt: shot.updatedAt, trade: trade)
            if let current = best {
                if candidate.updatedAt > current.updatedAt { best = candidate }
            } else {
                best = candidate
            }
        }
        return best?.trade
    }

    private func orderedShots(propertyID: UUID) -> [ShotMetadata] {
        reader.cameraLocalSessions(propertyID: propertyID)
            .sorted { $0.startedAt > $1.startedAt }
            .flatMap { session in
                (try? reader.cameraSessionMetadata(
                    propertyID: propertyID, sessionID: session.id
                ))?.shots ?? []
            }
    }
}
