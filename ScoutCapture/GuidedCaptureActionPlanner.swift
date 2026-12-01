import Foundation

enum GuidedCaptureRequest: Equatable {
    case select
    case retake
}

struct GuidedCaptureEvidence {
    let priorCheckpointShotID: UUID?
    let currentSessionShotIDs: Set<UUID>
    let priorGuidedShotIDs: Set<UUID>
    let priorMetadataKeyMatches: Bool

    static let none = GuidedCaptureEvidence(
        priorCheckpointShotID: nil,
        currentSessionShotIDs: [],
        priorGuidedShotIDs: [],
        priorMetadataKeyMatches: false
    )
}

struct GuidedCaptureFallback {
    let building: String
    let elevation: String
    let detailType: String
}

struct GuidedCapturePlan: Equatable {
    let guidedID: UUID
    let isRetake: Bool
    let building: String
    let elevation: String
    let detailType: String
    let angleIndex: Int
    let locationMode: String
    let captureIntentSource: String
}

enum GuidedCaptureDecision: Equatable {
    case alreadyCaptured
    case arm(GuidedCapturePlan)
}

protocol GuidedCaptureActionPlanning: Sendable {
    func plan(
        request: GuidedCaptureRequest,
        guidedShot: GuidedShot,
        sessionType: SessionType,
        fullDocumentationMode: FullDocumentationMode?,
        evidence: GuidedCaptureEvidence,
        fallback: GuidedCaptureFallback
    ) -> GuidedCaptureDecision
}

struct GuidedCaptureActionPlanner: GuidedCaptureActionPlanning {
    func plan(
        request: GuidedCaptureRequest,
        guidedShot: GuidedShot,
        sessionType: SessionType,
        fullDocumentationMode: FullDocumentationMode?,
        evidence: GuidedCaptureEvidence,
        fallback: GuidedCaptureFallback
    ) -> GuidedCaptureDecision {
        let isFollowUp = sessionType == .fullDocumentation &&
            fullDocumentationMode == .followUp
        let hasPriorPhoto = isFollowUp && (
            evidence.priorCheckpointShotID.map {
                !evidence.currentSessionShotIDs.contains($0)
            } == true ||
            evidence.priorGuidedShotIDs.contains(guidedShot.id) ||
            guidedShot.shot.map { evidence.priorGuidedShotIDs.contains($0.id) } == true ||
            evidence.priorMetadataKeyMatches
        )
        let isRetake = request == .retake || hasPriorPhoto
        if request == .select && guidedShot.isCompleted && !isRetake {
            return .alreadyCaptured
        }

        let building = trimmedNonEmpty(guidedShot.building) ?? fallback.building
        let elevation = trimmedNonEmpty(guidedShot.targetElevation) ?? fallback.elevation
        let detailType = trimmedNonEmpty(guidedShot.detailType) ?? fallback.detailType
        return .arm(GuidedCapturePlan(
            guidedID: guidedShot.id,
            isRetake: isRetake,
            building: building,
            elevation: elevation,
            detailType: detailType,
            angleIndex: max(1, guidedShot.angleIndex ?? 1),
            locationMode: elevation.caseInsensitiveCompare("Interior") == .orderedSame
                ? "Interior" : "Exterior",
            captureIntentSource: isRetake ? "retake" : "guided"
        ))
    }

    private func trimmedNonEmpty(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }
}
