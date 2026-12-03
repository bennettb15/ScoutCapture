import Foundation

/// Chooses the Session View action after fresh property status has been read.
protocol PropertyTapRoutePlanning {
    func route(_ state: PropertyTapRouteState) -> PropertyTapRoute
}

struct PropertyTapRouteState {
    let isCompletionUploading: Bool
    let hasPendingDeliverySession: Bool
    let hasPendingExportBadge: Bool
    let hasFastDraftResumeState: Bool
    let hasDraftBadge: Bool
    let hasLocalDraftSession: Bool
}

enum PropertyTapRoute: Equatable {
    case blockUploading
    case promptDelivery
    case openPendingExportGate
    case resumeFastDraft
    case chooseSessionType
    case openExistingDraft
    case draftUnavailable

    var logAction: String {
        switch self {
        case .blockUploading: return "blockFastLaneUploading"
        case .promptDelivery: return "promptDeliver"
        case .openPendingExportGate: return "openPendingExportGate"
        case .resumeFastDraft: return "resumeFastLaneDraft"
        case .chooseSessionType: return "showSessionTypePicker"
        case .openExistingDraft: return "openLegacyDraft"
        case .draftUnavailable: return "draftUnavailable"
        }
    }
}

struct PropertyTapRoutePlanner: PropertyTapRoutePlanning {
    func route(_ state: PropertyTapRouteState) -> PropertyTapRoute {
        if state.isCompletionUploading { return .blockUploading }
        if state.hasPendingDeliverySession { return .promptDelivery }
        if state.hasPendingExportBadge { return .openPendingExportGate }
        if state.hasFastDraftResumeState { return .resumeFastDraft }
        if !state.hasDraftBadge { return .chooseSessionType }
        return state.hasLocalDraftSession ? .openExistingDraft : .draftUnavailable
    }
}
