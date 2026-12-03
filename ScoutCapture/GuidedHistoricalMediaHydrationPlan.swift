import Foundation

struct GuidedHistoricalImageAvailability {
    let absolutePath: String?
    let relativePath: String
    let exists: Bool
}

struct GuidedHistoricalMediaHydrationPlan {
    func request(
        propertyID: UUID,
        currentSession: Session?,
        baselineSessionID: UUID?,
        guidedShot: GuidedShot,
        orderedSessions: [Session],
        metadataForSession: (UUID) -> SessionMetadata?,
        imageAvailability: (ShotMetadata, UUID) -> GuidedHistoricalImageAvailability
    ) -> FastLaneMediaRestoreRequest? {
        let matching = GuidedReferenceMatchPolicy()
        let key = matching.key(for: guidedShot)
        let priorSessions = GuidedReferenceSessionOrder().priorSessions(
            currentSession: currentSession,
            baselineSessionID: baselineSessionID,
            orderedSessions: orderedSessions
        )

        func requestInSession(_ session: Session) -> FastLaneMediaRestoreRequest? {
            guard let metadata = metadataForSession(session.id) else { return nil }
            let matchingShots = metadata.shots
                .filter {
                    LocalConflictRules.shotMetadataIsOrdinaryGuidedWork($0) &&
                    matching.matches($0, guidedShot: guidedShot, guidedKey: key)
                }
                .sorted { lhs, rhs in
                    if lhs.updatedAt != rhs.updatedAt { return lhs.updatedAt > rhs.updatedAt }
                    return lhs.createdAt > rhs.createdAt
                }

            for shot in matchingShots {
                let resolved = imageAvailability(shot, session.id)
                if resolved.exists { return nil }
                if resolved.absolutePath != nil {
                    return FastLaneMediaRestoreRequest(
                        propertyID: propertyID,
                        sessionID: session.id,
                        shotID: shot.shotID,
                        relativePathOverride: resolved.relativePath.isEmpty ? nil : resolved.relativePath
                    )
                }
            }
            return nil
        }

        for prior in priorSessions {
            if let request = requestInSession(prior) { return request }
        }
        if let baselineSessionID,
           let baselineSession = orderedSessions.first(where: { $0.id == baselineSessionID }),
           baselineSession.id != currentSession?.id {
            return requestInSession(baselineSession)
        }
        return nil
    }
}
