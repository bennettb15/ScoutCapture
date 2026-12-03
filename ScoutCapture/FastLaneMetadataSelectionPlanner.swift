import Foundation

/// Chooses a valid capture context after a camera metadata edit.
protocol FastLaneMetadataSelectionPlanning {
    func plan(
        _ input: FastLaneMetadataSelectionInput,
        detailOptions: (String, CaptureProfile) -> [String]
    ) -> FastLaneMetadataSelectionPlan
}

struct FastLaneMetadataSelectionInput {
    let proposed: FastRuntimeCaptureMetadata
    let current: FastRuntimeCaptureMetadata
    let fallbackProfile: CaptureProfile
    let buildingOptions: [String]
    let tradeOptions: [String]
    let isArmingGuided: Bool
}

struct FastLaneMetadataSelectionPlan {
    let context: FastRuntimeCaptureMetadata
    let profile: CaptureProfile
    let locationMode: String
}

struct FastLaneMetadataSelectionPlanner: FastLaneMetadataSelectionPlanning {
    func plan(
        _ input: FastLaneMetadataSelectionInput,
        detailOptions: (String, CaptureProfile) -> [String]
    ) -> FastLaneMetadataSelectionPlan {
        let normalized = FastRuntimeCaptureMetadata.normalizedContext(input.proposed, fallbackPosition: 1)
        let profile = CaptureProfile(storedValue: normalized.captureProfile) ?? input.fallbackProfile
        let mode = FastRuntimeCaptureMetadata.normalizedLocationMode(normalized.locationMode)
        let elevation = mode == "Interior"
            ? "Interior"
            : (["North", "South", "East", "West"].contains(normalized.elevation) ? normalized.elevation : "North")
        let details = detailOptions(mode, profile)
        let detail = details.contains(normalized.detailType) ? normalized.detailType : (details.first ?? "Overview")
        let buildingCode = FastLaneMetadataOptions.buildingCode(from: normalized.building)
        let building = input.buildingOptions.contains {
            FastLaneMetadataOptions.buildingCode(from: $0) == buildingCode
        } ? buildingCode : (input.buildingOptions.first.map(FastLaneMetadataOptions.buildingCode(from:)) ?? "B1")
        let context = FastRuntimeCaptureMetadata(
            captureProfile: profile.rawValue,
            locationMode: mode,
            building: building,
            elevation: elevation,
            detailType: detail,
            trade: FastLaneMetadataOptions.canonicalTradeLabel(normalized.trade, preferredOptions: input.tradeOptions),
            detailNote: normalized.detailNote,
            priority: normalized.priority,
            angleIndex: normalized.angleIndex,
            isGuided: input.isArmingGuided ? true : (normalized.isGuided ?? input.current.isGuided),
            isFlagged: input.isArmingGuided ? normalized.detailNote != nil : (normalized.isFlagged ?? input.current.isFlagged),
            issueID: input.isArmingGuided ? nil : (normalized.issueID ?? input.current.issueID),
            issueStatus: input.isArmingGuided && normalized.detailNote != nil
                ? Observation.Status.active.issueStatusValue
                : (input.isArmingGuided ? nil : (normalized.issueStatus ?? input.current.issueStatus)),
            captureIntentSource: normalized.captureIntentSource ?? input.current.captureIntentSource
        )
        return FastLaneMetadataSelectionPlan(context: context, profile: profile, locationMode: mode)
    }
}
