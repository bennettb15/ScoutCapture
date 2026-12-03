import Foundation

enum GuidedPhotoViewTarget: Equatable {
    case captured
    case reference
    case retired
}

struct GuidedPhotoCaptureContext {
    let sessionShotIDs: Set<UUID>
    let sessionStartedAt: Date?
    let sessionEndedAt: Date?
}

struct GuidedPhotoPreview {
    let title: String
    let detailID: String
    let asset: ReportAsset
    let viewerToken: Int
}

enum GuidedPhotoViewResolution {
    case preview(GuidedPhotoPreview)
    case unavailable(String)
}

@MainActor
protocol GuidedPhotoResolving {
    func isCapturedInCurrentSession(
        _ shot: Shot?,
        context: GuidedPhotoCaptureContext
    ) -> Bool

    func isCapturedInCurrentSession(
        _ guidedShot: GuidedShot,
        context: GuidedPhotoCaptureContext
    ) -> Bool

    func resolve(
        _ target: GuidedPhotoViewTarget,
        guidedShot: GuidedShot,
        referencePath: String?,
        detailID: String,
        context: GuidedPhotoCaptureContext
    ) -> GuidedPhotoViewResolution
}

// The panel asks for a photo to display. This adapter owns the current
// device's path and legacy-identifier lookup; another adapter can replace it.
struct LocalGuidedPhotoResolver: GuidedPhotoResolving {
    func isCapturedInCurrentSession(
        _ guidedShot: GuidedShot,
        context: GuidedPhotoCaptureContext
    ) -> Bool {
        isCapturedInCurrentSession(guidedShot.shot, context: context)
    }

    func isCapturedInCurrentSession(
        _ shot: Shot?,
        context: GuidedPhotoCaptureContext
    ) -> Bool {
        guard let shot,
              context.sessionShotIDs.contains(shot.id),
              let startedAt = context.sessionStartedAt,
              shot.capturedAt >= startedAt else { return false }
        if let endedAt = context.sessionEndedAt, shot.capturedAt > endedAt {
            return false
        }
        guard let path = trimmed(shot.imageLocalIdentifier) else { return false }
        return ReportAssetPathResolver.reportAsset(from: path) != nil
    }

    func resolve(
        _ target: GuidedPhotoViewTarget,
        guidedShot: GuidedShot,
        referencePath: String?,
        detailID: String,
        context: GuidedPhotoCaptureContext
    ) -> GuidedPhotoViewResolution {
        let source: String?
        let title: String
        let missingMessage: String
        switch target {
        case .captured:
            guard isCapturedInCurrentSession(guidedShot, context: context) else {
                return .unavailable("No captured image yet.")
            }
            source = trimmed(guidedShot.shot?.imageLocalIdentifier)
            title = "Captured Image"
            missingMessage = "No captured image yet."
        case .reference:
            source = trimmed(referencePath)
            title = "Reference Image"
            missingMessage = "No reference available"
        case .retired:
            source = trimmed(guidedShot.shot?.imageLocalIdentifier)
            title = "Retired Image"
            missingMessage = "No captured image yet."
        }
        guard let source else { return .unavailable(missingMessage) }
        let asset = ReportAssetPathResolver.reportAsset(from: source) ??
            (target == .retired ? ReportAssetPathResolver.reportAsset(fromPath: source) : nil)
        guard let asset else { return .unavailable("Image not available yet") }
        return .preview(GuidedPhotoPreview(
            title: title,
            detailID: detailID,
            asset: asset,
            viewerToken: source.hashValue
        ))
    }

    private func trimmed(_ value: String?) -> String? {
        let text = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return text.isEmpty ? nil : text
    }
}
