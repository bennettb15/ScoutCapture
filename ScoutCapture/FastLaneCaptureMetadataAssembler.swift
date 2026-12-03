import Foundation

protocol FastLaneCaptureMetadataAssembling {
    func assemble(_ input: FastLaneCaptureMetadataInput) -> FastRuntimeCaptureMetadata
}

struct FastLaneCaptureMetadataInput {
    let current: FastRuntimeCaptureMetadata
    let fallbackProfile: CaptureProfile
    let angleIndex: Int
    let decision: FastLaneNextCaptureDecision
    let supersedesShotID: UUID?
    let propertyName: String?
    let propertyAddress: String?
    let latitude: Double?
    let longitude: Double?
    let accuracyMeters: Double?
    let captureMode: String
    let lens: String?
    let appVersion: String?
    let osVersion: String
    let deviceModel: String
}

struct FastLaneCaptureMetadataAssembler: FastLaneCaptureMetadataAssembling {
    func assemble(_ input: FastLaneCaptureMetadataInput) -> FastRuntimeCaptureMetadata {
        let current = input.current
        let decision = input.decision
        return FastRuntimeCaptureMetadata(
            captureProfile: current.captureProfile ?? input.fallbackProfile.rawValue,
            locationMode: current.locationMode,
            building: current.building,
            elevation: current.elevation,
            detailType: current.detailType,
            trade: decision.isFlagged ? current.trade : nil,
            detailNote: current.detailNote,
            priority: current.priority,
            angleIndex: input.angleIndex,
            shotKey: current.shotKey,
            isGuided: decision.isGuided,
            isFlagged: decision.isFlagged,
            issueID: decision.issueID,
            issueStatus: decision.issueStatus,
            captureIntentSource: decision.captureIntentSource,
            supersedesShotID: input.supersedesShotID,
            propertyName: input.propertyName,
            propertyAddress: input.propertyAddress,
            latitude: input.latitude,
            longitude: input.longitude,
            accuracyMeters: input.accuracyMeters,
            captureMode: input.captureMode,
            lens: input.lens,
            appVersion: input.appVersion,
            osVersion: input.osVersion,
            deviceModel: input.deviceModel
        )
    }
}
