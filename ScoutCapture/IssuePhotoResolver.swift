import Foundation

enum IssuePhotoViewTarget: Equatable {
    case reference
    case captured
}

struct IssuePhotoContext {
    let currentSessionID: UUID?
    let sessionShotIDs: Set<UUID>
    let referencePath: String?
}

struct IssuePhotoPreview {
    let title: String
    let detailID: String
    let asset: ReportAsset
    let viewerToken: Int
    let propertyID: UUID
    let metadataSessionID: UUID?
}

enum IssuePhotoViewResolution {
    case preview(IssuePhotoPreview)
    case unavailable(String)
}

@MainActor
protocol IssuePhotoResolving {
    func availablePath(
        for target: IssuePhotoViewTarget,
        observation: Observation,
        context: IssuePhotoContext
    ) -> String?

    func resolve(
        _ target: IssuePhotoViewTarget,
        observation: Observation,
        context: IssuePhotoContext
    ) -> IssuePhotoViewResolution
}

// The panel requests the selected issue image. This adapter owns current
// session eligibility and local-path lookup; the viewer remains in the UI.
struct LocalIssuePhotoResolver: IssuePhotoResolving {
    func availablePath(
        for target: IssuePhotoViewTarget,
        observation: Observation,
        context: IssuePhotoContext
    ) -> String? {
        switch target {
        case .reference:
            return trimmed(context.referencePath)
        case .captured:
            guard let linkedID = observation.linkedShotID,
                  LocalConflictRules.issueLinkedShotIsCurrentSessionCapture(
                    linkedShotID: linkedID,
                    updatedInSessionID: observation.updatedInSessionID,
                    resolvedInSessionID: observation.resolvedInSessionID,
                    currentSessionID: context.currentSessionID,
                    currentSessionShotIDs: context.sessionShotIDs
                  ) else { return nil }
            return trimmed(observation.shots.first(where: {
                $0.id == linkedID
            })?.imageLocalIdentifier)
        }
    }

    func resolve(
        _ target: IssuePhotoViewTarget,
        observation: Observation,
        context: IssuePhotoContext
    ) -> IssuePhotoViewResolution {
        let missingMessage = target == .captured
            ? "No captured image yet." : "No reference available"
        guard let path = availablePath(
            for: target, observation: observation, context: context
        ), let asset = ContentView.reportAsset(from: path) else {
            return .unavailable(missingMessage)
        }
        let metadataSessionID: UUID?
        switch target {
        case .captured:
            metadataSessionID = observation.updatedInSessionID
                ?? observation.resolvedInSessionID
                ?? context.currentSessionID
                ?? observation.sessionID
        case .reference:
            metadataSessionID = observation.sessionID
                ?? observation.updatedInSessionID
                ?? context.currentSessionID
        }
        return .preview(IssuePhotoPreview(
            title: target == .captured ? "Captured Image" : "Reference Image",
            detailID: ContentView.conciseContextLabel(
                building: observation.building,
                elevation: observation.targetElevation,
                detailType: observation.detailType
            ),
            asset: asset,
            viewerToken: path.hashValue,
            propertyID: observation.propertyID,
            metadataSessionID: metadataSessionID
        ))
    }

    private func trimmed(_ value: String?) -> String? {
        let text = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return text.isEmpty ? nil : text
    }
}
