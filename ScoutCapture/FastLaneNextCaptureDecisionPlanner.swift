import Foundation

enum FastLaneCaptureIntent: Equatable {
    case free
    case guided(UUID)
    case flagged(UUID)
    case resolution(UUID)
    case retake(UUID)

    var source: String {
        switch self {
        case .free:
            return "free"
        case .guided:
            return "guided"
        case .flagged:
            return "flagged"
        case .resolution:
            return "resolution"
        case .retake:
            return "retake"
        }
    }

    var issueID: UUID? {
        switch self {
        case .flagged(let id), .resolution(let id):
            return id
        default:
            return nil
        }
    }

    var guidedID: UUID? {
        switch self {
        case .guided(let id):
            return id
        default:
            return nil
        }
    }
}


/// Classifies the next shutter press without owning camera hardware or persistence.
protocol FastLaneNextCaptureDecisionPlanning {
    func decide(
        current: FastRuntimeCaptureMetadata,
        intent: FastLaneCaptureIntent,
        sessionType: SessionType
    ) -> FastLaneNextCaptureDecision
}

struct FastLaneNextCaptureDecision {
    let isGuided: Bool
    let isFlagged: Bool
    let issueID: UUID?
    let issueStatus: String?
    let captureIntentSource: String
}

struct FastLaneNextCaptureDecisionPlanner: FastLaneNextCaptureDecisionPlanning {
    var newIssueID: () -> UUID = UUID.init

    func decide(
        current: FastRuntimeCaptureMetadata,
        intent: FastLaneCaptureIntent,
        sessionType: SessionType
    ) -> FastLaneNextCaptureDecision {
        let ordinaryGuided = sessionType != .punchlistVisit && current.detailNote == nil && intent == .free
        let isGuided: Bool
        switch intent {
        case .guided: isGuided = true
        case .free: isGuided = ordinaryGuided
        default: isGuided = false
        }
        let isFlagged: Bool
        switch intent {
        case .guided: isFlagged = current.detailNote != nil
        case .flagged, .resolution: isFlagged = true
        default: isFlagged = current.detailNote != nil
        }
        let issueStatus: String?
        switch intent {
        case .guided: issueStatus = isFlagged ? Observation.Status.active.issueStatusValue : nil
        case .flagged: issueStatus = Observation.Status.active.issueStatusValue
        default: issueStatus = current.detailNote == nil ? nil : Observation.Status.active.issueStatusValue
        }
        return FastLaneNextCaptureDecision(
            isGuided: isGuided,
            isFlagged: isFlagged,
            issueID: isFlagged ? (intent.issueID ?? newIssueID()) : nil,
            issueStatus: issueStatus,
            captureIntentSource: current.captureIntentSource ?? intent.source
        )
    }
}
