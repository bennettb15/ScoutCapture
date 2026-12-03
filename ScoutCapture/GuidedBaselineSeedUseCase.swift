import Foundation

protocol GuidedReferenceFileChecking {
    func guidedReferenceFileExists(atPath path: String) -> Bool
}

struct GuidedBaselineSeedUseCase {
    let fileChecker: any GuidedReferenceFileChecking

    func seed(
        from shots: [ShotMetadata],
        sessionFolderURL: URL
    ) -> [GuidedShot] {
        shots
            .filter { LocalConflictRules.shotMetadataIsOrdinaryGuidedWork($0) }
            .sorted { lhs, rhs in
                if lhs.createdAt != rhs.createdAt { return lhs.createdAt < rhs.createdAt }
                if lhs.angleIndex != rhs.angleIndex { return lhs.angleIndex < rhs.angleIndex }
                return lhs.shotID.uuidString < rhs.shotID.uuidString
            }
            .map { shot in
                let stampedRelative = shot.stampedRelativePath?
                    .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let originalRelative = shot.originalRelativePath
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                var referencePath: String?
                if !stampedRelative.isEmpty {
                    let path = sessionFolderURL
                        .appendingPathComponent(stampedRelative, isDirectory: false).path
                    if fileChecker.guidedReferenceFileExists(atPath: path) {
                        referencePath = path
                    }
                }
                if referencePath == nil, !originalRelative.isEmpty {
                    let path = sessionFolderURL
                        .appendingPathComponent(originalRelative, isDirectory: false).path
                    if fileChecker.guidedReferenceFileExists(atPath: path) {
                        referencePath = path
                    }
                }

                let title = CaptureContextLabel.concise(
                    building: shot.building,
                    elevation: shot.elevation,
                    detailType: shot.detailType
                )
                return GuidedShot(
                    id: shot.shotID,
                    title: title.isEmpty ? "Guided Shot" : title,
                    building: shot.building,
                    targetElevation: shot.elevation,
                    detailType: shot.detailType,
                    angleIndex: max(1, shot.angleIndex),
                    referenceImageLocalIdentifier: referencePath,
                    referenceImagePath: referencePath,
                    shot: nil,
                    isCompleted: false
                )
            }
    }
}
