import Foundation

/// Capture metadata shared by the shutter, storage, and cloud adapters.
struct FastRuntimeCaptureMetadata: Codable, Equatable {
    let captureProfile: String?
    let locationMode: String
    let building: String
    let elevation: String
    let detailType: String
    let trade: String?
    let detailNote: String?
    let priority: String?
    let angleIndex: Int
    let shotKey: String
    let isGuided: Bool?
    let isFlagged: Bool?
    let issueID: UUID?
    let issueStatus: String?
    let captureIntentSource: String?
    let supersedesShotID: UUID?
    let propertyName: String?
    let propertyAddress: String?
    let latitude: Double?
    let longitude: Double?
    let accuracyMeters: Double?
    let captureMode: String?
    let lens: String?
    let appVersion: String?
    let osVersion: String?
    let deviceModel: String?

    nonisolated init(
        captureProfile: String? = nil,
        locationMode: String? = nil,
        building: String? = nil,
        elevation: String? = nil,
        detailType: String? = nil,
        trade: String? = nil,
        detailNote: String? = nil,
        priority: String? = nil,
        angleIndex: Int? = nil,
        shotKey: String? = nil,
        isGuided: Bool? = nil,
        isFlagged: Bool? = nil,
        issueID: UUID? = nil,
        issueStatus: String? = nil,
        captureIntentSource: String? = nil,
        supersedesShotID: UUID? = nil,
        propertyName: String? = nil,
        propertyAddress: String? = nil,
        latitude: Double? = nil,
        longitude: Double? = nil,
        accuracyMeters: Double? = nil,
        captureMode: String? = nil,
        lens: String? = nil,
        appVersion: String? = nil,
        osVersion: String? = nil,
        deviceModel: String? = nil
    ) {
        let normalizedLocationMode = Self.normalizedLocationMode(locationMode)
        let normalizedBuilding = Self.normalizedText(building, fallback: "B1")
        let normalizedElevation = Self.normalizedText(
            elevation,
            fallback: normalizedLocationMode == "Interior" ? "Interior" : "North"
        )
        let normalizedDetailType = Self.normalizedText(detailType, fallback: "Overview")
        let normalizedTrade = Self.normalizedText(trade, fallback: "")
        let normalizedDetailNote = Self.normalizedText(detailNote, fallback: "")
        let normalizedPriority = Self.normalizedPriority(priority)
        let normalizedAngleIndex = max(1, angleIndex ?? 1)
        let trimmedCaptureProfile = (captureProfile ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let normalizedCaptureProfile: String?
        switch trimmedCaptureProfile {
        case CaptureProfile.residential.rawValue, CaptureProfile.commercial.rawValue:
            normalizedCaptureProfile = trimmedCaptureProfile
        default:
            normalizedCaptureProfile = nil
        }
        let normalizedShotKey = Self.normalizedText(
            shotKey,
            fallback: Self.makeShotKey(
                building: normalizedBuilding,
                elevation: normalizedElevation,
                detailType: normalizedDetailType,
                angleIndex: normalizedAngleIndex
            )
        )

        self.captureProfile = normalizedCaptureProfile
        self.locationMode = normalizedLocationMode
        self.building = normalizedBuilding
        self.elevation = normalizedElevation
        self.detailType = normalizedDetailType
        self.trade = normalizedTrade.isEmpty ? nil : normalizedTrade
        self.detailNote = normalizedDetailNote.isEmpty ? nil : normalizedDetailNote
        self.priority = normalizedPriority.isEmpty ? nil : normalizedPriority
        self.angleIndex = normalizedAngleIndex
        self.shotKey = normalizedShotKey
        self.isGuided = isGuided
        self.isFlagged = isFlagged
        self.issueID = issueID
        self.issueStatus = Self.normalizedText(issueStatus, fallback: "").isEmpty
            ? nil
            : Self.normalizedText(issueStatus, fallback: "")
        let normalizedIntent = Self.normalizedText(captureIntentSource, fallback: "")
        self.captureIntentSource = normalizedIntent.isEmpty ? nil : normalizedIntent
        self.supersedesShotID = supersedesShotID
        self.propertyName = propertyName
        self.propertyAddress = propertyAddress
        self.latitude = latitude
        self.longitude = longitude
        self.accuracyMeters = accuracyMeters
        self.captureMode = captureMode
        self.lens = lens
        self.appVersion = appVersion
        self.osVersion = osVersion
        self.deviceModel = deviceModel
    }

    nonisolated func withAngleIndex(_ angleIndex: Int) -> FastRuntimeCaptureMetadata {
        FastRuntimeCaptureMetadata(
            captureProfile: captureProfile,
            locationMode: locationMode,
            building: building,
            elevation: elevation,
            detailType: detailType,
            trade: trade,
            detailNote: detailNote,
            priority: priority,
            angleIndex: max(1, angleIndex),
            shotKey: nil,
            isGuided: isGuided,
            isFlagged: isFlagged,
            issueID: issueID,
            issueStatus: issueStatus,
            captureIntentSource: captureIntentSource,
            supersedesShotID: supersedesShotID,
            propertyName: propertyName,
            propertyAddress: propertyAddress,
            latitude: latitude,
            longitude: longitude,
            accuracyMeters: accuracyMeters,
            captureMode: captureMode,
            lens: lens,
            appVersion: appVersion,
            osVersion: osVersion,
            deviceModel: deviceModel
        )
    }

    nonisolated func withCaptureProfile(_ profile: CaptureProfile) -> FastRuntimeCaptureMetadata {
        FastRuntimeCaptureMetadata(
            captureProfile: profile.rawValue,
            locationMode: locationMode,
            building: building,
            elevation: elevation,
            detailType: detailType,
            trade: trade,
            detailNote: detailNote,
            priority: priority,
            angleIndex: angleIndex,
            isGuided: isGuided,
            isFlagged: isFlagged,
            issueID: issueID,
            issueStatus: issueStatus,
            captureIntentSource: captureIntentSource,
            supersedesShotID: supersedesShotID,
            propertyName: propertyName,
            propertyAddress: propertyAddress,
            latitude: latitude,
            longitude: longitude,
            accuracyMeters: accuracyMeters,
            captureMode: captureMode,
            lens: lens,
            appVersion: appVersion,
            osVersion: osVersion,
            deviceModel: deviceModel
        )
    }

    nonisolated func reclassified(
        building: String,
        elevation: String,
        detailType: String,
        angleIndex: Int
    ) -> FastRuntimeCaptureMetadata {
        FastRuntimeCaptureMetadata(
            captureProfile: captureProfile,
            locationMode: elevation.caseInsensitiveCompare("Interior") == .orderedSame ? "Interior" : "Exterior",
            building: building,
            elevation: elevation,
            detailType: detailType,
            trade: trade,
            detailNote: detailNote,
            priority: priority,
            angleIndex: angleIndex,
            isGuided: isGuided,
            isFlagged: isFlagged,
            issueID: issueID,
            issueStatus: issueStatus,
            captureIntentSource: captureIntentSource,
            supersedesShotID: supersedesShotID,
            propertyName: propertyName,
            propertyAddress: propertyAddress,
            latitude: latitude,
            longitude: longitude,
            accuracyMeters: accuracyMeters,
            captureMode: captureMode,
            lens: lens,
            appVersion: appVersion,
            osVersion: osVersion,
            deviceModel: deviceModel
        )
    }
}

extension FastRuntimeCaptureMetadata {
    nonisolated static func normalizedContext(
        _ value: FastRuntimeCaptureMetadata?,
        fallbackLocationMode: String? = nil,
        fallbackPosition: Int = 1
    ) -> FastRuntimeCaptureMetadata {
        FastRuntimeCaptureMetadata(
            captureProfile: value?.captureProfile,
            locationMode: value?.locationMode ?? fallbackLocationMode,
            building: value?.building,
            elevation: value?.elevation,
            detailType: value?.detailType,
            trade: value?.trade,
            detailNote: value?.detailNote,
            priority: value?.priority,
            angleIndex: value?.angleIndex ?? fallbackPosition,
            shotKey: value?.shotKey,
            isGuided: value?.isGuided,
            isFlagged: value?.isFlagged,
            issueID: value?.issueID,
            issueStatus: value?.issueStatus,
            captureIntentSource: value?.captureIntentSource,
            supersedesShotID: value?.supersedesShotID,
            propertyName: value?.propertyName,
            propertyAddress: value?.propertyAddress,
            latitude: value?.latitude,
            longitude: value?.longitude,
            accuracyMeters: value?.accuracyMeters,
            captureMode: value?.captureMode,
            lens: value?.lens,
            appVersion: value?.appVersion,
            osVersion: value?.osVersion,
            deviceModel: value?.deviceModel
        )
    }

    nonisolated static func normalizedLocationMode(_ value: String?) -> String {
        let normalized = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return normalized == "interior" ? "Interior" : "Exterior"
    }

    nonisolated static func normalizedText(_ value: String?, fallback: String) -> String {
        let trimmed = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? fallback : trimmed
    }

    nonisolated static func normalizedPriority(_ value: String?) -> String {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        switch trimmed.lowercased() {
        case "low": return "Low"
        case "medium": return "Medium"
        case "high": return "High"
        case "critical": return "Critical"
        default: return ""
        }
    }

    nonisolated static func makeShotKey(
        building: String, elevation: String, detailType: String, angleIndex: Int
    ) -> String {
        func normalize(_ value: String) -> String {
            value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        }
        let normalizedElevation = CanonicalElevation.normalize(elevation) ?? elevation
        return "\(normalize(building))|\(normalize(normalizedElevation))|\(normalize(detailType))|\(max(1, angleIndex))"
    }
}
