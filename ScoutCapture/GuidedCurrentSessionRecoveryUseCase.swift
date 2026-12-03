import Foundation

struct GuidedCurrentSessionRecoveryUseCase {
    func recover(
        from metadata: SessionMetadata,
        session: Session,
        sessionFolderURL: URL
    ) -> [GuidedShot] {
        guard metadata.propertyID == session.propertyID,
              metadata.sessionID == session.id else {
            return []
        }

        var recovered = metadata.guidedShots
            .filter { !$0.isRetired && $0.status != .retired }
        var representedShotIDs = Set(recovered.compactMap { $0.shot?.id })
        var representedKeys = Set(recovered.map { guidedShot in
            ShotMetadata.makeShotKey(
                building: guidedShot.building ?? "",
                elevation: guidedShot.targetElevation ?? "",
                detailType: guidedShot.detailType ?? "",
                angleIndex: max(1, guidedShot.angleIndex ?? 1)
            ).lowercased()
        })

        for shot in metadata.shots
            .filter({ shot in
                LocalConflictRules.shotMetadataIsOrdinaryGuidedWork(shot) &&
                shot.sessionID == session.id &&
                shot.lifecycleState.isActiveForDefaultWorkflows &&
                shot.createdAt >= session.startedAt &&
                (session.endedAt.map { shot.createdAt <= $0 } ?? true)
            })
            .sorted(by: { lhs, rhs in
                if lhs.createdAt != rhs.createdAt { return lhs.createdAt < rhs.createdAt }
                if lhs.angleIndex != rhs.angleIndex { return lhs.angleIndex < rhs.angleIndex }
                return lhs.shotID.uuidString < rhs.shotID.uuidString
            }) {
            let key = shot.shotKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? ShotMetadata.makeShotKey(
                    building: shot.building,
                    elevation: shot.elevation,
                    detailType: shot.detailType,
                    angleIndex: max(1, shot.angleIndex)
                ).lowercased()
                : shot.shotKey.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !representedShotIDs.contains(shot.shotID),
                  !representedKeys.contains(key) else {
                continue
            }

            let relativePath = shot.originalRelativePath.trimmingCharacters(in: .whitespacesAndNewlines)
            let localIdentifier = relativePath.isEmpty
                ? nil
                : sessionFolderURL.appendingPathComponent(relativePath, isDirectory: false).path
            let title = CaptureContextLabel.concise(
                building: shot.building,
                elevation: shot.elevation,
                detailType: shot.detailType
            )
            recovered.append(
                GuidedShot(
                    id: shot.shotID,
                    title: title.isEmpty ? "Guided Shot" : title,
                    building: shot.building,
                    targetElevation: shot.elevation,
                    detailType: shot.detailType,
                    angleIndex: max(1, shot.angleIndex),
                    referenceImageLocalIdentifier: nil,
                    referenceImagePath: nil,
                    shot: Shot(
                        id: shot.shotID,
                        capturedAt: shot.createdAt,
                        imageLocalIdentifier: localIdentifier,
                        note: shot.noteText
                    ),
                    isCompleted: false
                )
            )
            representedShotIDs.insert(shot.shotID)
            representedKeys.insert(key)
        }

        return recovered
    }
}
