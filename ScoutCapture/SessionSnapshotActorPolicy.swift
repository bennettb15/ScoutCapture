import Foundation

/// Resolves the actor shown in a session snapshot and stamps missing actor fields
/// without changing an existing capture identity.
struct SessionSnapshotActorPolicy {
    static func resolve(
        metadata: SessionMetadata,
        fallbackUserID: UUID?,
        fallbackEmail: String?
    ) -> DraftCheckpointActorIdentity? {
        let firstShot = metadata.shots.sorted { lhs, rhs in
            if lhs.createdAt != rhs.createdAt { return lhs.createdAt < rhs.createdAt }
            return lhs.shotID.uuidString < rhs.shotID.uuidString
        }.first
        let userID = firstShot?.capturedByUserID
            ?? firstShot?.uploadedByUserID
            ?? metadata.capturedByUserID
            ?? metadata.uploadedByUserID
            ?? metadata.actorUserID
            ?? fallbackUserID
        let email = trimmedNonEmpty(firstShot?.capturedByEmail)
            ?? trimmedNonEmpty(firstShot?.uploadedByEmail)
            ?? trimmedNonEmpty(metadata.capturedByEmail)
            ?? trimmedNonEmpty(metadata.uploadedByEmail)
            ?? trimmedNonEmpty(metadata.actorEmail)
            ?? trimmedNonEmpty(fallbackEmail)
        guard userID != nil || email != nil else { return nil }
        return DraftCheckpointActorIdentity(userID: userID, email: email)
    }

    static func stamp(_ metadata: SessionMetadata, with actor: DraftCheckpointActorIdentity?) -> SessionMetadata {
        guard let actor else { return metadata }
        var enriched = metadata
        enriched.capturedByUserID = enriched.capturedByUserID ?? actor.userID
        enriched.capturedByEmail = trimmedNonEmpty(enriched.capturedByEmail) ?? actor.email
        enriched.uploadedByUserID = actor.userID ?? enriched.uploadedByUserID
        enriched.uploadedByEmail = actor.email ?? trimmedNonEmpty(enriched.uploadedByEmail)
        enriched.actorUserID = enriched.actorUserID ?? enriched.capturedByUserID ?? enriched.uploadedByUserID
        enriched.actorEmail = trimmedNonEmpty(enriched.actorEmail) ?? enriched.capturedByEmail ?? enriched.uploadedByEmail
        enriched.shots = enriched.shots.map { shot in
            var stampedShot = shot
            stampedShot.capturedByUserID = stampedShot.capturedByUserID ?? actor.userID
            stampedShot.capturedByEmail = trimmedNonEmpty(stampedShot.capturedByEmail) ?? actor.email
            stampedShot.uploadedByUserID = actor.userID ?? stampedShot.uploadedByUserID
            stampedShot.uploadedByEmail = actor.email ?? trimmedNonEmpty(stampedShot.uploadedByEmail)
            return stampedShot
        }
        return enriched
    }

    private static func trimmedNonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
