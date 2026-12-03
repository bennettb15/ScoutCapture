import Foundation

protocol GuidedChecklistLoading: GuidedChecklistPersisting, GuidedReferenceFileChecking {
    var currentSession: Session? { get }
    func cameraGuidedShots(propertyID: UUID) throws -> [GuidedShot]
    func cameraSessionMetadata(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata
    func cameraSessionFolderURL(propertyID: UUID, sessionID: UUID) -> URL
}

struct GuidedChecklistLoadUseCase {
    let store: any GuidedChecklistLoading

    func load(
        propertyID: UUID,
        sessionID: UUID?,
        baselineSessionID: UUID?,
        hasBaseline: Bool,
        activeObservations: () -> [Observation],
        suppressionEvidence: ([Observation]) -> LocalConflictRules.ActiveFlaggedGuidedSuppressionEvidence,
        photoAvailable: (String) -> Bool
    ) -> [GuidedShot] {
        let visibility = GuidedChecklistVisibilityPolicy()
        let persistence = GuidedChecklistPersistenceUseCase(store: store)

        if let existing = try? store.cameraGuidedShots(propertyID: propertyID), !existing.isEmpty {
            let normalized = GuidedAnglePolicy.normalizedWithStableAngles(existing)
            let observations = activeObservations()
            let evidence = suppressionEvidence(observations)
            let persisted = visibility.persistable(
                from: normalized,
                activeFlaggedObservations: observations,
                suppressionEvidence: evidence
            )
            if persisted != existing {
                try? store.cameraSaveGuidedShots(persisted, propertyID: propertyID)
            }
            let session = sessionID.flatMap { id in
                store.cameraLocalSessions(propertyID: propertyID).first { $0.id == id }
                    ?? store.currentSession
            }
            let metadata = sessionID.flatMap { id in
                try? store.cameraSessionMetadata(propertyID: propertyID, sessionID: id)
            }
            let scoped = GuidedCurrentSessionScopePolicy().scope(
                persisted, sessionID: sessionID, session: session,
                metadata: metadata, photoAvailable: photoAvailable
            )
            let visible = visibility.visible(
                from: scoped,
                activeFlaggedObservations: observations,
                suppressionEvidence: evidence
            )
            persistence.syncIfPersisted(visible, propertyID: propertyID, sessionID: sessionID)
            return visible
        }

        guard let sessionID else { return [] }
        if let metadata = try? store.cameraSessionMetadata(propertyID: propertyID, sessionID: sessionID),
           let session = (store.cameraLocalSessions(propertyID: propertyID)
                .first { $0.id == sessionID } ?? store.currentSession) {
            let recovered = GuidedCurrentSessionRecoveryUseCase().recover(
                from: metadata,
                session: session,
                sessionFolderURL: store.cameraSessionFolderURL(
                    propertyID: propertyID, sessionID: sessionID
                )
            )
            if !recovered.isEmpty {
                let normalized = GuidedAnglePolicy.normalizedWithStableAngles(recovered)
                let observations = activeObservations()
                let evidence = suppressionEvidence(observations)
                let visible = visibility.visible(
                    from: normalized,
                    activeFlaggedObservations: observations,
                    suppressionEvidence: evidence
                )
                try? store.cameraSaveGuidedShots(
                    visibility.persistable(
                        from: normalized,
                        activeFlaggedObservations: observations,
                        suppressionEvidence: evidence
                    ),
                    propertyID: propertyID
                )
                persistence.syncIfPersisted(visible, propertyID: propertyID, sessionID: sessionID)
                print("[GuidedSeed] session=\(sessionID.uuidString) recoveredCount=\(normalized.count) source=current_session_metadata")
                return visible
            }
        }

        guard hasBaseline, let baselineSessionID,
              let baselineMetadata = try? store.cameraSessionMetadata(
                propertyID: propertyID, sessionID: baselineSessionID
              ) else {
            print("[GuidedSeed] session=\(sessionID.uuidString) seededCount=0")
            return []
        }
        let seeded = GuidedBaselineSeedUseCase(fileChecker: store).seed(
            from: baselineMetadata.shots,
            sessionFolderURL: store.cameraSessionFolderURL(
                propertyID: propertyID, sessionID: baselineSessionID
            )
        )
        let normalized = GuidedAnglePolicy.normalizedWithStableAngles(seeded)
        let observations = activeObservations()
        let evidence = suppressionEvidence(observations)
        let visible = visibility.visible(
            from: normalized,
            activeFlaggedObservations: observations,
            suppressionEvidence: evidence
        )
        if !normalized.isEmpty {
            try? store.cameraSaveGuidedShots(
                visibility.persistable(
                    from: normalized,
                    activeFlaggedObservations: observations,
                    suppressionEvidence: evidence
                ),
                propertyID: propertyID
            )
            persistence.syncIfPersisted(visible, propertyID: propertyID, sessionID: sessionID)
        }
        print("[GuidedSeed] session=\(sessionID.uuidString) seededCount=\(visible.count)")
        return visible
    }
}
