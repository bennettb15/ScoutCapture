import Foundation

struct IssueViewerPhotoSelectionPolicy {
    func localIdentifier(
        for observation: Observation,
        isCaptured: Bool,
        currentSessionID: UUID?,
        preferredReferencePath: String?,
        resolvedReferencePath: String?
    ) -> String? {
        let rawPath: String?
        if isCaptured {
            rawPath = CapturedIssuePhotoPolicy().localIdentifier(
                for: observation,
                currentSessionID: currentSessionID
            )
        } else {
            rawPath = preferredReferencePath
                ?? resolvedReferencePath
                ?? observation.shots.sorted { $0.capturedAt < $1.capturedAt }
                    .first?.imageLocalIdentifier
        }
        let path = rawPath?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return path.isEmpty ? nil : path
    }
}
