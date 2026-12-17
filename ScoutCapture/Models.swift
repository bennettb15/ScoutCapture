import Foundation
import UIKit
import UniformTypeIdentifiers

enum OriginalPhotoFormat {
    static let fileExtension = "jpg"
    static let utType: UTType = .jpeg
    static let quality: CGFloat = 0.92

    static func defaultFilename(for shotID: UUID) -> String {
        "\(shotID.uuidString).\(fileExtension)"
    }

    static func legacyHEICFilename(for shotID: UUID) -> String {
        "\(shotID.uuidString).heic"
    }
}

enum CanonicalElevation {
    nonisolated static func normalize(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let lowered = trimmed.lowercased()

        if lowered == "north elevation" || lowered == "north" { return "North" }
        if lowered == "south elevation" || lowered == "south" { return "South" }
        if lowered == "east elevation" || lowered == "east" { return "East" }
        if lowered == "west elevation" || lowered == "west" { return "West" }
        return trimmed
    }
}

// A camera checklist is a view of captured material, not a predefined list of detail names.
struct ElevationChecklistCapture: Equatable {
    let shotID: UUID
    let building: String
    let elevation: String
    let detailType: String
    let angleIndex: Int
}

struct ElevationChecklistRow: Identifiable, Equatable {
    let id: String
    let title: String
    let photoCount: Int
    let angleCount: Int
    let targetAngleCount: Int?

    var note: String? { nil }

    var countLabel: String {
        if let targetAngleCount { return "\(angleCount)/\(targetAngleCount)" }
        return "\(photoCount)"
    }

    var showsCompletionIndicator: Bool { targetAngleCount != nil }
    var isComplete: Bool { targetAngleCount.map { angleCount >= $0 } ?? false }
}

enum ElevationChecklist {
    static func rows(
        captures: [ElevationChecklistCapture],
        building: String,
        elevation: String
    ) -> [ElevationChecklistRow] {
        func key(_ value: String) -> String {
            value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        }
        let buildingKey = key(building)
        let elevationKey = key(CanonicalElevation.normalize(elevation) ?? elevation)
        var grouped: [String: (title: String, photos: Int, angles: Set<Int>)] = [:]
        var seenShots: Set<UUID> = []
        for capture in captures {
            guard seenShots.insert(capture.shotID).inserted,
                  key(capture.building) == buildingKey,
                  key(CanonicalElevation.normalize(capture.elevation) ?? capture.elevation) == elevationKey else { continue }
            let title = capture.detailType.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { continue }
            let detailKey = key(title)
            var group = grouped[detailKey] ?? (title: title, photos: 0, angles: Set<Int>())
            group.photos += 1
            group.angles.insert(max(1, capture.angleIndex))
            grouped[detailKey] = group
        }
        func row(_ id: String, title: String, target: Int?) -> ElevationChecklistRow {
            let group = grouped[id]
            return ElevationChecklistRow(
                id: id, title: title, photoCount: group?.photos ?? 0,
                angleCount: group?.angles.count ?? 0, targetAngleCount: target
            )
        }
        let summary = [
            row("overview", title: "Overview", target: 1),
            row("elevation", title: "Elevation", target: 3)
        ]
        let details = grouped.keys.filter { $0 != "overview" && $0 != "elevation" }.sorted()
        return summary + details.map { key in row(key, title: grouped[key]!.title, target: nil) }
    }
}

enum CaptureProfile: String, Codable, CaseIterable, Equatable {
    case residential
    case commercial

    init?(storedValue: String?) {
        guard let storedValue else { return nil }
        self.init(rawValue: storedValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }

    var title: String {
        switch self {
        case .residential: "Residential"
        case .commercial: "Commercial"
        }
    }
}

enum SessionType: String, Codable, CaseIterable, Equatable {
    case fullDocumentation = "full_documentation"
    case punchlistVisit = "punchlist_visit"

    var title: String {
        switch self {
        case .fullDocumentation:
            return "Full Documentation"
        case .punchlistVisit:
            return "Punchlist Visit"
        }
    }
}

enum FullDocumentationMode: String, Codable, Equatable {
    case completeCapture = "complete_capture"
    case followUp = "follow_up"
}

struct SessionMetadata: Codable {
    var schemaVersion: Int
    var propertyID: UUID
    var sessionID: UUID
    var sessionType: SessionType
    var fullDocumentationMode: FullDocumentationMode
    var orgID: UUID?
    var orgNameAtCapture: String?
    var folderIDAtCapture: String?
    var propertyNameAtCapture: String?
    var propertyNameAtExport: String?
    var primaryContactNameAtCapture: String?
    var primaryContactEmailAtCapture: String?
    var propertyAddressAtCapture: String?
    var propertyStreetAtCapture: String?
    var propertyCityAtCapture: String?
    var propertyStateAtCapture: String?
    var propertyZipAtCapture: String?
    var propertyPhoneAtCapture: String?
    var timeZoneIdentifierAtCapture: String
    var timeZoneOffsetAtCapture: String
    var timeZoneOffsetMinutesAtCapture: Int?
    var captureProfile: String?
    var capturedByUserID: UUID?
    var capturedByEmail: String?
    var uploadedByUserID: UUID?
    var uploadedByEmail: String?
    var actorUserID: UUID?
    var actorEmail: String?
    var startedAt: Date
    var sessionStartedAtLocal: String
    var endedAt: Date?
    var sessionEndedAtLocal: String?
    var status: Session.Status
    var isBaselineSession: Bool
    var exportedAt: Date?
    var isSealed: Bool
    var firstDeliveredAt: Date?
    var reExportExpiresAt: Date?
    var appVersion: String
    var deviceModel: String
    var osVersion: String
    var shots: [ShotMetadata]
    var issues: [IssueMetadata]
    var guidedShots: [GuidedShot]

    var flaggedIssues: [IssueMetadata] {
        issues.filter {
            SessionMetadata.trimmedNonEmpty($0.issueStatus)?.lowercased() == "active"
        }
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion
        case propertyID
        case propertyId
        case sessionID
        case sessionType
        case session_type
        case fullDocumentationMode
        case orgID
        case orgId
        case orgNameAtCapture
        case orgName
        case folderIDAtCapture
        case folderId
        case propertyNameAtCapture
        case propertyName
        case propertyNameAtExport
        case primaryContactNameAtCapture
        case primaryContactName
        case clientName
        case contactName
        case primaryContactEmailAtCapture
        case primaryContactEmail
        case clientEmail
        case contactEmail
        case propertyAddressAtCapture
        case propertyAddress
        case propertyStreetAtCapture
        case propertyStreet
        case propertyCityAtCapture
        case propertyCity
        case propertyStateAtCapture
        case propertyState
        case propertyZipAtCapture
        case propertyZip
        case propertyPhoneAtCapture
        case primaryContactPhone
        case clientPhone
        case contactPhone
        case timeZoneIdentifierAtCapture
        case timeZoneOffsetAtCapture
        case timeZoneOffsetMinutesAtCapture
        case captureProfile
        case capture_profile
        case capturedByUserID
        case capturedByUserId
        case capturedByEmail
        case captured_by_user_id
        case captured_by_email
        case uploadedByUserID
        case uploadedByUserId
        case uploadedByEmail
        case uploaded_by_user_id
        case uploaded_by_email
        case actorUserID
        case actorUserId
        case actorEmail
        case actor_user_id
        case actor_email
        case building
        case elevation
        case detailType
        case startedAt
        case sessionStartedAtLocal
        case endedAt
        case sessionEndedAtLocal
        case status
        case isBaselineSession
        case exportedAt
        case isSealed
        case firstDeliveredAt
        case reExportExpiresAt
        case appVersion
        case deviceModel
        case osVersion
        case shots
        case issues
        case flaggedIssues
        case guidedShots
    }

    init(
        schemaVersion: Int,
        propertyID: UUID,
        sessionID: UUID,
        sessionType: SessionType = .fullDocumentation,
        fullDocumentationMode: FullDocumentationMode = .completeCapture,
        orgID: UUID? = nil,
        orgNameAtCapture: String? = nil,
        folderIDAtCapture: String? = nil,
        propertyNameAtCapture: String?,
        propertyNameAtExport: String?,
        primaryContactNameAtCapture: String? = nil,
        primaryContactEmailAtCapture: String? = nil,
        propertyAddressAtCapture: String? = nil,
        propertyStreetAtCapture: String? = nil,
        propertyCityAtCapture: String? = nil,
        propertyStateAtCapture: String? = nil,
        propertyZipAtCapture: String? = nil,
        propertyPhoneAtCapture: String? = nil,
        timeZoneIdentifierAtCapture: String = TimeZone.current.identifier,
        timeZoneOffsetAtCapture: String = "+00:00",
        timeZoneOffsetMinutesAtCapture: Int? = nil,
        captureProfile: String? = nil,
        capturedByUserID: UUID? = nil,
        capturedByEmail: String? = nil,
        uploadedByUserID: UUID? = nil,
        uploadedByEmail: String? = nil,
        actorUserID: UUID? = nil,
        actorEmail: String? = nil,
        startedAt: Date,
        sessionStartedAtLocal: String = "",
        endedAt: Date?,
        sessionEndedAtLocal: String? = nil,
        status: Session.Status,
        isBaselineSession: Bool,
        exportedAt: Date?,
        isSealed: Bool = false,
        firstDeliveredAt: Date? = nil,
        reExportExpiresAt: Date? = nil,
        appVersion: String,
        deviceModel: String,
        osVersion: String,
        shots: [ShotMetadata],
        issues: [IssueMetadata],
        guidedShots: [GuidedShot] = []
    ) {
        self.schemaVersion = schemaVersion
        self.propertyID = propertyID
        self.sessionID = sessionID
        self.sessionType = sessionType
        self.fullDocumentationMode = fullDocumentationMode
        self.orgID = orgID
        self.orgNameAtCapture = SessionMetadata.trimmedNonEmpty(orgNameAtCapture)
        self.folderIDAtCapture = SessionMetadata.trimmedNonEmpty(folderIDAtCapture)
        self.propertyNameAtCapture = propertyNameAtCapture
        self.propertyNameAtExport = propertyNameAtExport
        self.primaryContactNameAtCapture = SessionMetadata.trimmedNonEmpty(primaryContactNameAtCapture)
        self.primaryContactEmailAtCapture = SessionMetadata.trimmedNonEmpty(primaryContactEmailAtCapture)
        self.propertyAddressAtCapture = SessionMetadata.trimmedNonEmpty(propertyAddressAtCapture)
        self.propertyStreetAtCapture = SessionMetadata.trimmedNonEmpty(propertyStreetAtCapture)
        self.propertyCityAtCapture = SessionMetadata.trimmedNonEmpty(propertyCityAtCapture)
        self.propertyStateAtCapture = SessionMetadata.trimmedNonEmpty(propertyStateAtCapture)
        self.propertyZipAtCapture = SessionMetadata.trimmedNonEmpty(propertyZipAtCapture)
        self.propertyPhoneAtCapture = SessionMetadata.trimmedNonEmpty(propertyPhoneAtCapture)
        self.timeZoneIdentifierAtCapture = timeZoneIdentifierAtCapture.trimmingCharacters(in: .whitespacesAndNewlines)
        self.timeZoneOffsetAtCapture = timeZoneOffsetAtCapture.trimmingCharacters(in: .whitespacesAndNewlines)
        self.timeZoneOffsetMinutesAtCapture = timeZoneOffsetMinutesAtCapture
        self.captureProfile = SessionMetadata.trimmedNonEmpty(captureProfile)
        self.capturedByUserID = capturedByUserID
        self.capturedByEmail = SessionMetadata.trimmedNonEmpty(capturedByEmail)
        self.uploadedByUserID = uploadedByUserID
        self.uploadedByEmail = SessionMetadata.trimmedNonEmpty(uploadedByEmail)
        self.actorUserID = actorUserID ?? capturedByUserID ?? uploadedByUserID
        self.actorEmail = SessionMetadata.trimmedNonEmpty(actorEmail) ?? SessionMetadata.trimmedNonEmpty(capturedByEmail) ?? SessionMetadata.trimmedNonEmpty(uploadedByEmail)
        self.startedAt = startedAt
        self.sessionStartedAtLocal = sessionStartedAtLocal.trimmingCharacters(in: .whitespacesAndNewlines)
        self.endedAt = endedAt
        self.sessionEndedAtLocal = SessionMetadata.trimmedNonEmpty(sessionEndedAtLocal)
        self.status = status
        self.isBaselineSession = isBaselineSession
        self.exportedAt = exportedAt
        self.isSealed = isSealed
        self.firstDeliveredAt = firstDeliveredAt
        self.reExportExpiresAt = reExportExpiresAt
        self.appVersion = appVersion
        self.deviceModel = deviceModel
        self.osVersion = osVersion
        self.shots = shots
        self.issues = issues
        self.guidedShots = guidedShots
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        propertyID = try c.decodeIfPresent(UUID.self, forKey: .propertyID)
            ?? c.decode(UUID.self, forKey: .propertyId)
        sessionID = try c.decode(UUID.self, forKey: .sessionID)
        sessionType = try c.decodeIfPresent(SessionType.self, forKey: .sessionType)
            ?? c.decodeIfPresent(SessionType.self, forKey: .session_type)
            ?? .fullDocumentation
        fullDocumentationMode = try c.decodeIfPresent(FullDocumentationMode.self, forKey: .fullDocumentationMode) ?? .completeCapture
        orgID = try c.decodeIfPresent(UUID.self, forKey: .orgID)
            ?? c.decodeIfPresent(UUID.self, forKey: .orgId)
        orgNameAtCapture = SessionMetadata.trimmedNonEmpty(
            try c.decodeIfPresent(String.self, forKey: .orgNameAtCapture)
                ?? c.decodeIfPresent(String.self, forKey: .orgName)
        )
        folderIDAtCapture = SessionMetadata.trimmedNonEmpty(
            try c.decodeIfPresent(String.self, forKey: .folderIDAtCapture)
                ?? c.decodeIfPresent(String.self, forKey: .folderId)
        )
        propertyNameAtCapture = try c.decodeIfPresent(String.self, forKey: .propertyNameAtCapture)
            ?? c.decodeIfPresent(String.self, forKey: .propertyName)
        propertyNameAtExport = try c.decodeIfPresent(String.self, forKey: .propertyNameAtExport)
        primaryContactNameAtCapture = SessionMetadata.trimmedNonEmpty(
            try c.decodeIfPresent(String.self, forKey: .primaryContactNameAtCapture)
                ?? c.decodeIfPresent(String.self, forKey: .primaryContactName)
                ?? c.decodeIfPresent(String.self, forKey: .clientName)
                ?? c.decodeIfPresent(String.self, forKey: .contactName)
        )
        primaryContactEmailAtCapture = SessionMetadata.trimmedNonEmpty(
            try c.decodeIfPresent(String.self, forKey: .primaryContactEmailAtCapture)
                ?? c.decodeIfPresent(String.self, forKey: .primaryContactEmail)
                ?? c.decodeIfPresent(String.self, forKey: .clientEmail)
                ?? c.decodeIfPresent(String.self, forKey: .contactEmail)
        )
        propertyAddressAtCapture = SessionMetadata.trimmedNonEmpty(
            try c.decodeIfPresent(String.self, forKey: .propertyAddressAtCapture)
                ?? c.decodeIfPresent(String.self, forKey: .propertyAddress)
        )
        propertyStreetAtCapture = SessionMetadata.trimmedNonEmpty(
            try c.decodeIfPresent(String.self, forKey: .propertyStreetAtCapture)
                ?? c.decodeIfPresent(String.self, forKey: .propertyStreet)
        )
        propertyCityAtCapture = SessionMetadata.trimmedNonEmpty(
            try c.decodeIfPresent(String.self, forKey: .propertyCityAtCapture)
                ?? c.decodeIfPresent(String.self, forKey: .propertyCity)
        )
        propertyStateAtCapture = SessionMetadata.trimmedNonEmpty(
            try c.decodeIfPresent(String.self, forKey: .propertyStateAtCapture)
                ?? c.decodeIfPresent(String.self, forKey: .propertyState)
        )
        propertyZipAtCapture = SessionMetadata.trimmedNonEmpty(
            try c.decodeIfPresent(String.self, forKey: .propertyZipAtCapture)
                ?? c.decodeIfPresent(String.self, forKey: .propertyZip)
        )
        propertyPhoneAtCapture = SessionMetadata.trimmedNonEmpty(
            try c.decodeIfPresent(String.self, forKey: .propertyPhoneAtCapture)
                ?? c.decodeIfPresent(String.self, forKey: .primaryContactPhone)
                ?? c.decodeIfPresent(String.self, forKey: .clientPhone)
                ?? c.decodeIfPresent(String.self, forKey: .contactPhone)
        )
        timeZoneIdentifierAtCapture = try c.decodeIfPresent(String.self, forKey: .timeZoneIdentifierAtCapture)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? TimeZone.current.identifier
        timeZoneOffsetAtCapture = try c.decodeIfPresent(String.self, forKey: .timeZoneOffsetAtCapture)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? "+00:00"
        timeZoneOffsetMinutesAtCapture = try c.decodeIfPresent(Int.self, forKey: .timeZoneOffsetMinutesAtCapture)
        captureProfile = SessionMetadata.trimmedNonEmpty(
            try c.decodeIfPresent(String.self, forKey: .captureProfile)
                ?? c.decodeIfPresent(String.self, forKey: .capture_profile)
        )
        capturedByUserID = try c.decodeIfPresent(UUID.self, forKey: .capturedByUserID)
            ?? c.decodeIfPresent(UUID.self, forKey: .capturedByUserId)
            ?? c.decodeIfPresent(UUID.self, forKey: .captured_by_user_id)
        capturedByEmail = SessionMetadata.trimmedNonEmpty(
            try c.decodeIfPresent(String.self, forKey: .capturedByEmail)
                ?? c.decodeIfPresent(String.self, forKey: .captured_by_email)
        )
        uploadedByUserID = try c.decodeIfPresent(UUID.self, forKey: .uploadedByUserID)
            ?? c.decodeIfPresent(UUID.self, forKey: .uploadedByUserId)
            ?? c.decodeIfPresent(UUID.self, forKey: .uploaded_by_user_id)
        uploadedByEmail = SessionMetadata.trimmedNonEmpty(
            try c.decodeIfPresent(String.self, forKey: .uploadedByEmail)
                ?? c.decodeIfPresent(String.self, forKey: .uploaded_by_email)
        )
        actorUserID = try c.decodeIfPresent(UUID.self, forKey: .actorUserID)
            ?? c.decodeIfPresent(UUID.self, forKey: .actorUserId)
            ?? c.decodeIfPresent(UUID.self, forKey: .actor_user_id)
            ?? capturedByUserID
            ?? uploadedByUserID
        actorEmail = SessionMetadata.trimmedNonEmpty(
            try c.decodeIfPresent(String.self, forKey: .actorEmail)
                ?? c.decodeIfPresent(String.self, forKey: .actor_email)
        ) ?? capturedByEmail ?? uploadedByEmail
        startedAt = try c.decodeIfPresent(Date.self, forKey: .startedAt) ?? Date()
        sessionStartedAtLocal = try c.decodeIfPresent(String.self, forKey: .sessionStartedAtLocal)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        endedAt = try c.decodeIfPresent(Date.self, forKey: .endedAt)
        sessionEndedAtLocal = SessionMetadata.trimmedNonEmpty(try c.decodeIfPresent(String.self, forKey: .sessionEndedAtLocal))
        status = try c.decodeIfPresent(Session.Status.self, forKey: .status) ?? .draft
        isBaselineSession = try c.decodeIfPresent(Bool.self, forKey: .isBaselineSession) ?? false
        exportedAt = try c.decodeIfPresent(Date.self, forKey: .exportedAt)
        let decodedIsSealed = try c.decodeIfPresent(Bool.self, forKey: .isSealed)
        isSealed = decodedIsSealed ?? (status == .completed)
        firstDeliveredAt = try c.decodeIfPresent(Date.self, forKey: .firstDeliveredAt) ?? exportedAt
        if let explicitExpiry = try c.decodeIfPresent(Date.self, forKey: .reExportExpiresAt) {
            reExportExpiresAt = explicitExpiry
        } else if let deliveredAt = firstDeliveredAt {
            reExportExpiresAt = Calendar.current.date(byAdding: .day, value: 7, to: deliveredAt)
        } else {
            reExportExpiresAt = nil
        }
        appVersion = try c.decodeIfPresent(String.self, forKey: .appVersion) ?? "unknown"
        deviceModel = try c.decodeIfPresent(String.self, forKey: .deviceModel) ?? "unknown"
        osVersion = try c.decodeIfPresent(String.self, forKey: .osVersion) ?? "unknown"
        shots = try c.decodeIfPresent([ShotMetadata].self, forKey: .shots) ?? []
        let decodedFlaggedIssues = try c.decodeIfPresent([IssueMetadata].self, forKey: .flaggedIssues)
        issues = try c.decodeIfPresent([IssueMetadata].self, forKey: .issues) ?? decodedFlaggedIssues ?? []
        guidedShots = try c.decodeIfPresent([GuidedShot].self, forKey: .guidedShots) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(schemaVersion, forKey: .schemaVersion)
        try c.encode(propertyID, forKey: .propertyID)
        try c.encode(propertyID, forKey: .propertyId)
        try c.encode(sessionID, forKey: .sessionID)
        try c.encode(sessionType, forKey: .sessionType)
        try c.encode(sessionType, forKey: .session_type)
        try c.encode(fullDocumentationMode, forKey: .fullDocumentationMode)
        try c.encodeIfPresent(orgID, forKey: .orgID)
        try c.encodeIfPresent(orgID, forKey: .orgId)
        try c.encodeIfPresent(SessionMetadata.trimmedNonEmpty(orgNameAtCapture), forKey: .orgNameAtCapture)
        try c.encodeIfPresent(SessionMetadata.trimmedNonEmpty(orgNameAtCapture), forKey: .orgName)
        try c.encodeIfPresent(SessionMetadata.trimmedNonEmpty(folderIDAtCapture), forKey: .folderIDAtCapture)
        try c.encodeIfPresent(SessionMetadata.trimmedNonEmpty(folderIDAtCapture), forKey: .folderId)
        try c.encodeIfPresent(propertyNameAtCapture, forKey: .propertyNameAtCapture)
        try c.encodeIfPresent(propertyNameAtExport ?? propertyNameAtCapture, forKey: .propertyName)
        try c.encodeIfPresent(propertyNameAtExport, forKey: .propertyNameAtExport)
        try c.encodeIfPresent(SessionMetadata.trimmedNonEmpty(primaryContactNameAtCapture), forKey: .primaryContactNameAtCapture)
        try c.encodeIfPresent(SessionMetadata.trimmedNonEmpty(primaryContactNameAtCapture), forKey: .primaryContactName)
        try c.encodeIfPresent(SessionMetadata.trimmedNonEmpty(primaryContactEmailAtCapture), forKey: .primaryContactEmailAtCapture)
        try c.encodeIfPresent(SessionMetadata.trimmedNonEmpty(primaryContactEmailAtCapture), forKey: .primaryContactEmail)
        try c.encodeIfPresent(SessionMetadata.trimmedNonEmpty(propertyAddressAtCapture), forKey: .propertyAddressAtCapture)
        try c.encodeIfPresent(SessionMetadata.trimmedNonEmpty(propertyAddressAtCapture), forKey: .propertyAddress)
        try c.encodeIfPresent(SessionMetadata.trimmedNonEmpty(propertyStreetAtCapture), forKey: .propertyStreetAtCapture)
        try c.encodeIfPresent(SessionMetadata.trimmedNonEmpty(propertyStreetAtCapture), forKey: .propertyStreet)
        try c.encodeIfPresent(SessionMetadata.trimmedNonEmpty(propertyCityAtCapture), forKey: .propertyCityAtCapture)
        try c.encodeIfPresent(SessionMetadata.trimmedNonEmpty(propertyCityAtCapture), forKey: .propertyCity)
        try c.encodeIfPresent(SessionMetadata.trimmedNonEmpty(propertyStateAtCapture), forKey: .propertyStateAtCapture)
        try c.encodeIfPresent(SessionMetadata.trimmedNonEmpty(propertyStateAtCapture), forKey: .propertyState)
        try c.encodeIfPresent(SessionMetadata.trimmedNonEmpty(propertyZipAtCapture), forKey: .propertyZipAtCapture)
        try c.encodeIfPresent(SessionMetadata.trimmedNonEmpty(propertyZipAtCapture), forKey: .propertyZip)
        try c.encodeIfPresent(SessionMetadata.trimmedNonEmpty(propertyPhoneAtCapture), forKey: .propertyPhoneAtCapture)
        try c.encodeIfPresent(SessionMetadata.trimmedNonEmpty(propertyPhoneAtCapture), forKey: .primaryContactPhone)
        try c.encode(timeZoneIdentifierAtCapture.trimmingCharacters(in: .whitespacesAndNewlines), forKey: .timeZoneIdentifierAtCapture)
        try c.encode(timeZoneOffsetAtCapture.trimmingCharacters(in: .whitespacesAndNewlines), forKey: .timeZoneOffsetAtCapture)
        try c.encodeIfPresent(timeZoneOffsetMinutesAtCapture, forKey: .timeZoneOffsetMinutesAtCapture)
        try c.encodeIfPresent(SessionMetadata.trimmedNonEmpty(captureProfile), forKey: .captureProfile)
        try c.encodeIfPresent(SessionMetadata.trimmedNonEmpty(captureProfile), forKey: .capture_profile)
        let resolvedActorUserID = actorUserID ?? capturedByUserID ?? uploadedByUserID
        let resolvedActorEmail = SessionMetadata.trimmedNonEmpty(actorEmail) ?? SessionMetadata.trimmedNonEmpty(capturedByEmail) ?? SessionMetadata.trimmedNonEmpty(uploadedByEmail)
        try c.encodeIfPresent(capturedByUserID, forKey: .capturedByUserID)
        try c.encodeIfPresent(capturedByUserID, forKey: .capturedByUserId)
        try c.encodeIfPresent(capturedByUserID, forKey: .captured_by_user_id)
        try c.encodeIfPresent(SessionMetadata.trimmedNonEmpty(capturedByEmail), forKey: .capturedByEmail)
        try c.encodeIfPresent(SessionMetadata.trimmedNonEmpty(capturedByEmail), forKey: .captured_by_email)
        try c.encodeIfPresent(uploadedByUserID, forKey: .uploadedByUserID)
        try c.encodeIfPresent(uploadedByUserID, forKey: .uploadedByUserId)
        try c.encodeIfPresent(uploadedByUserID, forKey: .uploaded_by_user_id)
        try c.encodeIfPresent(SessionMetadata.trimmedNonEmpty(uploadedByEmail), forKey: .uploadedByEmail)
        try c.encodeIfPresent(SessionMetadata.trimmedNonEmpty(uploadedByEmail), forKey: .uploaded_by_email)
        try c.encodeIfPresent(resolvedActorUserID, forKey: .actorUserID)
        try c.encodeIfPresent(resolvedActorUserID, forKey: .actorUserId)
        try c.encodeIfPresent(resolvedActorUserID, forKey: .actor_user_id)
        try c.encodeIfPresent(resolvedActorEmail, forKey: .actorEmail)
        try c.encodeIfPresent(resolvedActorEmail, forKey: .actor_email)
        try c.encodeIfPresent(shots.first?.building.trimmingCharacters(in: .whitespacesAndNewlines), forKey: .building)
        try c.encodeIfPresent(shots.first?.elevation.trimmingCharacters(in: .whitespacesAndNewlines), forKey: .elevation)
        try c.encodeIfPresent(shots.first?.detailType.trimmingCharacters(in: .whitespacesAndNewlines), forKey: .detailType)
        try c.encode(startedAt, forKey: .startedAt)
        try c.encode(sessionStartedAtLocal.trimmingCharacters(in: .whitespacesAndNewlines), forKey: .sessionStartedAtLocal)
        try c.encodeIfPresent(endedAt, forKey: .endedAt)
        try c.encodeIfPresent(SessionMetadata.trimmedNonEmpty(sessionEndedAtLocal), forKey: .sessionEndedAtLocal)
        try c.encode(status, forKey: .status)
        try c.encode(isBaselineSession, forKey: .isBaselineSession)
        try c.encodeIfPresent(exportedAt, forKey: .exportedAt)
        try c.encode(isSealed, forKey: .isSealed)
        try c.encodeIfPresent(firstDeliveredAt, forKey: .firstDeliveredAt)
        try c.encodeIfPresent(reExportExpiresAt, forKey: .reExportExpiresAt)
        try c.encode(appVersion, forKey: .appVersion)
        try c.encode(deviceModel, forKey: .deviceModel)
        try c.encode(osVersion, forKey: .osVersion)
        try c.encode(shots, forKey: .shots)
        try c.encode(issues, forKey: .issues)
        try c.encode(flaggedIssues, forKey: .flaggedIssues)
        try c.encode(guidedShots, forKey: .guidedShots)
    }

    nonisolated static func trimmedNonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

extension SessionMetadata {
    static var empty: SessionMetadata {
        SessionMetadata(
            schemaVersion: 1,
            propertyID: UUID(),
            sessionID: UUID(),
            propertyNameAtCapture: nil,
            propertyNameAtExport: nil,
            startedAt: Date(),
            endedAt: nil,
            status: .draft,
            isBaselineSession: false,
            exportedAt: nil,
            isSealed: false,
            appVersion: "",
            deviceModel: "",
            osVersion: "",
            shots: [],
            issues: [],
            guidedShots: []
        )
    }
}

struct Organization: Codable, Identifiable, Equatable {
    let id: UUID
    var name: String
    var contacts: [OrganizationContact]

    init(id: UUID = UUID(), name: String, contacts: [OrganizationContact] = []) {
        self.id = id
        self.name = name
        self.contacts = contacts
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case orgId
        case name
        case orgName
        case contacts
        case orgContacts
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id)
            ?? c.decode(UUID.self, forKey: .orgId)
        name = try c.decodeIfPresent(String.self, forKey: .name)
            ?? c.decode(String.self, forKey: .orgName)
        contacts = try c.decodeIfPresent([OrganizationContact].self, forKey: .contacts)
            ?? c.decodeIfPresent([OrganizationContact].self, forKey: .orgContacts)
            ?? []
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(id, forKey: .orgId)
        try c.encode(name, forKey: .name)
        try c.encode(name, forKey: .orgName)
        try c.encode(contacts, forKey: .contacts)
        try c.encode(contacts, forKey: .orgContacts)
    }
}

struct OrganizationContact: Codable, Identifiable, Equatable {
    let id: UUID
    var name: String
    var phone: String?
    var email: String?

    init(
        id: UUID = UUID(),
        name: String,
        phone: String? = nil,
        email: String? = nil
    ) {
        self.id = id
        self.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.phone = OrganizationContact.trimmedNonEmpty(phone)
        self.email = OrganizationContact.trimmedNonEmpty(email)
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case contactId
        case name
        case phone
        case email
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id)
            ?? c.decodeIfPresent(UUID.self, forKey: .contactId)
            ?? UUID()
        name = try c.decode(String.self, forKey: .name).trimmingCharacters(in: .whitespacesAndNewlines)
        phone = OrganizationContact.trimmedNonEmpty(try c.decodeIfPresent(String.self, forKey: .phone))
        email = OrganizationContact.trimmedNonEmpty(try c.decodeIfPresent(String.self, forKey: .email))
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(id, forKey: .contactId)
        try c.encode(name.trimmingCharacters(in: .whitespacesAndNewlines), forKey: .name)
        try c.encodeIfPresent(OrganizationContact.trimmedNonEmpty(phone), forKey: .phone)
        try c.encodeIfPresent(OrganizationContact.trimmedNonEmpty(email), forKey: .email)
    }

    private static func trimmedNonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

enum ShotLifecycleState: String, Codable, CaseIterable, Equatable {
    case active
    case retired
    case superseded

    var isActiveForDefaultWorkflows: Bool {
        self == .active
    }

    var isHistorical: Bool {
        switch self {
        case .active:
            return false
        case .retired, .superseded:
            return true
        }
    }

    var isRetired: Bool {
        self == .retired
    }

    var isSuperseded: Bool {
        self == .superseded
    }

    var shouldAppearInDefaultGallery: Bool {
        isActiveForDefaultWorkflows
    }

    var shouldAppearInDefaultReports: Bool {
        isActiveForDefaultWorkflows
    }

    var shouldAppearInDefaultExports: Bool {
        isActiveForDefaultWorkflows
    }
}

enum ShotLifecycleValidationError: Equatable {
    case selfSupersession(shotID: UUID)
    case replacementCycle(shotIDs: [UUID])
}

enum ShotLifecycleRules {
    static func validateReplacement(
        shotID: UUID,
        supersededByShotID: UUID?
    ) -> [ShotLifecycleValidationError] {
        guard supersededByShotID == shotID else { return [] }
        return [.selfSupersession(shotID: shotID)]
    }

    static func validateReplacementLinks(
        supersededByShotIDByShotID: [UUID: UUID]
    ) -> [ShotLifecycleValidationError] {
        var errors: [ShotLifecycleValidationError] = []
        let nonSelfReplacementLinks = supersededByShotIDByShotID.filter { shotID, replacementID in
            shotID != replacementID
        }

        for (shotID, replacementID) in supersededByShotIDByShotID where shotID == replacementID {
            errors.append(.selfSupersession(shotID: shotID))
        }

        var processed: Set<UUID> = []

        for shotID in nonSelfReplacementLinks.keys where !processed.contains(shotID) {
            if let cycle = replacementCycle(
                startingAt: shotID,
                supersededByShotIDByShotID: nonSelfReplacementLinks,
                processed: &processed
            ) {
                errors.append(.replacementCycle(shotIDs: cycle))
            }
        }

        return errors
    }

    private static func replacementCycle(
        startingAt shotID: UUID,
        supersededByShotIDByShotID: [UUID: UUID],
        processed: inout Set<UUID>
    ) -> [UUID]? {
        var path: [UUID] = []
        var pathIndexByShotID: [UUID: Int] = [:]
        var current: UUID? = shotID

        while let currentShotID = current {
            if let cycleStartIndex = pathIndexByShotID[currentShotID] {
                let cycle = Array(path[cycleStartIndex...])
                processed.formUnion(path)
                return cycle
            }

            if processed.contains(currentShotID) {
                processed.formUnion(path)
                return nil
            }

            pathIndexByShotID[currentShotID] = path.count
            path.append(currentShotID)
            current = supersededByShotIDByShotID[currentShotID]
        }

        processed.formUnion(path)
        return nil
    }
}

struct ShotMetadata: Codable, Identifiable, Equatable {
    let shotID: UUID
    // Deprecated duplication kept for backwards compatibility with existing readers.
    let propertyID: UUID
    // Deprecated duplication kept for backwards compatibility with existing readers.
    let sessionID: UUID
    let createdAt: Date
    var capturedAtLocal: String?
    var updatedAt: Date
    var capturedByUserID: UUID?
    var capturedByEmail: String?
    var uploadedByUserID: UUID?
    var uploadedByEmail: String?
    var building: String
    var elevation: String
    var detailType: String
    var angleIndex: Int
    var trade: String?
    var priority: String?
    var shotKey: String
    var isGuided: Bool
    var isFlagged: Bool
    var issueID: UUID?
    var issueStatus: String?
    var captureKind: String?
    var firstCaptureKind: String?
    var noteText: String?
    var noteCategory: String?
    var originalFilename: String
    var originalRelativePath: String
    var originalByteSize: Int?
    var storageBucket: String?
    var storagePath: String?
    var checksumSHA256: String?
    var byteSize: Int?
    var uploadState: String
    var uploadAttempts: Int
    var lastUploadError: String?
    var stampedFilename: String?
    var stampedRelativePath: String?
    var captureMode: String?
    var lens: String?
    var exifOrientation: Int?
    // Legacy orientation string retained only for backwards decode compatibility.
    var orientation: String?
    var latitude: Double?
    var longitude: Double?
    var accuracyMeters: Double?
    var imageWidth: Int?
    var imageHeight: Int?
    var lifecycleState: ShotLifecycleState
    var retiredAt: Date?
    var retiredReason: String?
    var retiredByUserID: UUID?
    var supersededByShotID: UUID?
    var supersedesShotID: UUID?
    var replacementReason: String?
    var hiddenFromReports: Bool?
    var hiddenFromGallery: Bool?
    var lifecycleUpdatedAt: Date?

    var id: UUID { shotID }
    var isActiveForDefaultWorkflows: Bool { lifecycleState.isActiveForDefaultWorkflows }
    var isHistorical: Bool { lifecycleState.isHistorical }
    var isRetired: Bool { lifecycleState.isRetired }
    var isSuperseded: Bool { lifecycleState.isSuperseded }
    var shouldAppearInDefaultGallery: Bool {
        hiddenFromGallery.map { !$0 } ?? lifecycleState.shouldAppearInDefaultGallery
    }
    var shouldAppearInDefaultReports: Bool {
        hiddenFromReports.map { !$0 } ?? lifecycleState.shouldAppearInDefaultReports
    }
    var shouldAppearInDefaultExports: Bool { lifecycleState.shouldAppearInDefaultExports }

    var logicalShotIdentity: String {
        let normalizedKey = shotKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? ShotMetadata.makeShotKey(
                building: building,
                elevation: CanonicalElevation.normalize(elevation) ?? elevation,
                detailType: detailType,
                angleIndex: max(1, angleIndex)
            ).lowercased()
            : shotKey.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let lane: String
        let flaggedLane = isFlagged
            || issueID != nil
            || ShotMetadata.trimmedNonEmpty(issueStatus) != nil
            || ShotMetadata.trimmedNonEmpty(captureKind) != nil
        if flaggedLane {
            let issueComponent = issueID?.uuidString.lowercased() ?? "no-issue"
            lane = "flagged|\(issueComponent)"
        } else {
            lane = "normal"
        }
        return "\(sessionID.uuidString.lowercased())|\(lane)|\(normalizedKey)"
    }

    private enum CodingKeys: String, CodingKey {
        case shotID
        case propertyID
        case sessionID
        case createdAt
        case capturedAtLocal
        case shotCreatedAtLocal // legacy
        case updatedAt
        case shotUpdatedAtLocal // legacy
        case capturedByUserID
        case capturedByUserId
        case capturedByEmail
        case captured_by_user_id
        case captured_by_email
        case uploadedByUserID
        case uploadedByUserId
        case uploadedByEmail
        case uploaded_by_user_id
        case uploaded_by_email
        case building
        case elevation
        case detailType
        case angleIndex
        case shotKey
        case shotName
        case isGuided
        case isFlagged
        case issueID
        case issueId
        case issueStatus
        case currentReason
        case propertyName
        case captureKind
        case firstCaptureKind
        case noteText
        case noteCategory
        case originalFilename
        case originalRelativePath
        case originalByteSize
        case storageBucket
        case storagePath
        case checksumSHA256
        case checksum_sha256
        case byteSize
        case byte_size
        case uploadState
        case upload_state
        case uploadAttempts
        case upload_attempts
        case lastUploadError
        case last_upload_error
        case stampedFilename
        case stampedRelativePath
        case captureMode
        case lens
        case exifOrientation
        case orientation // legacy
        case latitude
        case longitude
        case accuracyMeters
        case imageWidth
        case imageHeight
        case lifecycleState
        case retiredAt
        case retiredReason
        case retiredByUserID
        case supersededByShotID
        case supersedesShotID
        case replacementReason
        case hiddenFromReports
        case hiddenFromGallery
        case lifecycleUpdatedAt
        case logicalShotIdentity
        case trade
        case priority
    }

    init(
        shotID: UUID,
        propertyID: UUID,
        sessionID: UUID,
        createdAt: Date,
        capturedAtLocal: String? = nil,
        updatedAt: Date,
        capturedByUserID: UUID? = nil,
        capturedByEmail: String? = nil,
        uploadedByUserID: UUID? = nil,
        uploadedByEmail: String? = nil,
        building: String,
        elevation: String,
        detailType: String,
        angleIndex: Int,
        trade: String? = nil,
        priority: String? = nil,
        shotKey: String,
        isGuided: Bool,
        isFlagged: Bool,
        issueID: UUID?,
        issueStatus: String?,
        captureKind: String? = nil,
        firstCaptureKind: String? = nil,
        noteText: String?,
        noteCategory: String?,
        originalFilename: String,
        originalRelativePath: String,
        originalByteSize: Int?,
        storageBucket: String? = nil,
        storagePath: String? = nil,
        checksumSHA256: String? = nil,
        byteSize: Int? = nil,
        uploadState: String = "pending",
        uploadAttempts: Int = 0,
        lastUploadError: String? = nil,
        stampedFilename: String?,
        stampedRelativePath: String?,
        captureMode: String?,
        lens: String?,
        exifOrientation: Int?,
        orientation: String? = nil,
        latitude: Double?,
        longitude: Double?,
        accuracyMeters: Double?,
        imageWidth: Int?,
        imageHeight: Int?,
        lifecycleState: ShotLifecycleState = .active,
        retiredAt: Date? = nil,
        retiredReason: String? = nil,
        retiredByUserID: UUID? = nil,
        supersededByShotID: UUID? = nil,
        supersedesShotID: UUID? = nil,
        replacementReason: String? = nil,
        hiddenFromReports: Bool? = nil,
        hiddenFromGallery: Bool? = nil,
        lifecycleUpdatedAt: Date? = nil
    ) {
        self.shotID = shotID
        self.propertyID = propertyID
        self.sessionID = sessionID
        self.createdAt = createdAt
        self.capturedAtLocal = ShotMetadata.trimmedNonEmpty(capturedAtLocal)
        self.updatedAt = updatedAt
        self.capturedByUserID = capturedByUserID
        self.capturedByEmail = ShotMetadata.trimmedNonEmpty(capturedByEmail)
        self.uploadedByUserID = uploadedByUserID
        self.uploadedByEmail = ShotMetadata.trimmedNonEmpty(uploadedByEmail)
        self.building = building
        self.elevation = elevation
        self.detailType = detailType
        self.angleIndex = angleIndex
        self.trade = ShotMetadata.trimmedNonEmpty(trade)
        self.priority = ShotMetadata.normalizedPriority(priority)
        self.shotKey = shotKey
        self.isGuided = isGuided
        self.isFlagged = isFlagged
        self.issueID = issueID
        self.issueStatus = issueStatus
        self.captureKind = ShotMetadata.trimmedNonEmpty(captureKind)
        self.firstCaptureKind = ShotMetadata.trimmedNonEmpty(firstCaptureKind)
        self.noteText = noteText
        self.noteCategory = noteCategory
        self.originalFilename = originalFilename
        self.originalRelativePath = originalRelativePath
        self.originalByteSize = originalByteSize
        self.storageBucket = ShotMetadata.trimmedNonEmpty(storageBucket)
        self.storagePath = ShotMetadata.trimmedNonEmpty(storagePath)
        self.checksumSHA256 = ShotMetadata.trimmedNonEmpty(checksumSHA256)
        self.byteSize = byteSize
        self.uploadState = ShotMetadata.normalizedUploadState(uploadState)
        self.uploadAttempts = max(0, uploadAttempts)
        self.lastUploadError = ShotMetadata.trimmedNonEmpty(lastUploadError)
        self.stampedFilename = stampedFilename
        self.stampedRelativePath = stampedRelativePath
        self.captureMode = captureMode
        self.lens = lens
        self.exifOrientation = ShotMetadata.validExifOrientation(exifOrientation)
        self.orientation = orientation
        self.latitude = latitude
        self.longitude = longitude
        self.accuracyMeters = accuracyMeters
        self.imageWidth = imageWidth
        self.imageHeight = imageHeight
        self.lifecycleState = lifecycleState
        self.retiredAt = retiredAt
        self.retiredReason = ShotMetadata.trimmedNonEmpty(retiredReason)
        self.retiredByUserID = retiredByUserID
        self.supersededByShotID = supersededByShotID
        self.supersedesShotID = supersedesShotID
        self.replacementReason = ShotMetadata.trimmedNonEmpty(replacementReason)
        self.hiddenFromReports = hiddenFromReports
        self.hiddenFromGallery = hiddenFromGallery
        self.lifecycleUpdatedAt = lifecycleUpdatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        shotID = try c.decode(UUID.self, forKey: .shotID)
        propertyID = try c.decodeIfPresent(UUID.self, forKey: .propertyID) ?? UUID()
        sessionID = try c.decodeIfPresent(UUID.self, forKey: .sessionID) ?? UUID()
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        let explicitCapturedLocal = ShotMetadata.trimmedNonEmpty(try c.decodeIfPresent(String.self, forKey: .capturedAtLocal))
        let legacyCreatedLocal = ShotMetadata.trimmedNonEmpty(try c.decodeIfPresent(String.self, forKey: .shotCreatedAtLocal))
        let legacyUpdatedLocal = ShotMetadata.trimmedNonEmpty(try c.decodeIfPresent(String.self, forKey: .shotUpdatedAtLocal))
        capturedAtLocal = explicitCapturedLocal ?? legacyUpdatedLocal ?? legacyCreatedLocal
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? createdAt
        capturedByUserID = try c.decodeIfPresent(UUID.self, forKey: .capturedByUserID)
            ?? c.decodeIfPresent(UUID.self, forKey: .capturedByUserId)
            ?? c.decodeIfPresent(UUID.self, forKey: .captured_by_user_id)
        capturedByEmail = ShotMetadata.trimmedNonEmpty(
            try c.decodeIfPresent(String.self, forKey: .capturedByEmail)
                ?? c.decodeIfPresent(String.self, forKey: .captured_by_email)
        )
        uploadedByUserID = try c.decodeIfPresent(UUID.self, forKey: .uploadedByUserID)
            ?? c.decodeIfPresent(UUID.self, forKey: .uploadedByUserId)
            ?? c.decodeIfPresent(UUID.self, forKey: .uploaded_by_user_id)
        uploadedByEmail = ShotMetadata.trimmedNonEmpty(
            try c.decodeIfPresent(String.self, forKey: .uploadedByEmail)
                ?? c.decodeIfPresent(String.self, forKey: .uploaded_by_email)
        )
        building = try c.decodeIfPresent(String.self, forKey: .building) ?? ""
        elevation = CanonicalElevation.normalize(try c.decodeIfPresent(String.self, forKey: .elevation)) ?? ""
        detailType = try c.decodeIfPresent(String.self, forKey: .detailType) ?? ""
        angleIndex = max(1, try c.decodeIfPresent(Int.self, forKey: .angleIndex) ?? 1)
        trade = ShotMetadata.trimmedNonEmpty(try c.decodeIfPresent(String.self, forKey: .trade))
        priority = ShotMetadata.normalizedPriority(try c.decodeIfPresent(String.self, forKey: .priority))
        let decodedShotKey = try c.decodeIfPresent(String.self, forKey: .shotKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        shotKey = decodedShotKey.isEmpty
            ? ShotMetadata.makeShotKey(building: building, elevation: elevation, detailType: detailType, angleIndex: angleIndex)
            : decodedShotKey
        isGuided = try c.decodeIfPresent(Bool.self, forKey: .isGuided) ?? false
        isFlagged = try c.decodeIfPresent(Bool.self, forKey: .isFlagged) ?? false
        issueID = try c.decodeIfPresent(UUID.self, forKey: .issueID)
            ?? c.decodeIfPresent(UUID.self, forKey: .issueId)
        issueStatus = try c.decodeIfPresent(String.self, forKey: .issueStatus)
        captureKind = ShotMetadata.trimmedNonEmpty(try c.decodeIfPresent(String.self, forKey: .captureKind))
        firstCaptureKind = ShotMetadata.trimmedNonEmpty(try c.decodeIfPresent(String.self, forKey: .firstCaptureKind))
        noteText = try c.decodeIfPresent(String.self, forKey: .noteText)
        noteCategory = try c.decodeIfPresent(String.self, forKey: .noteCategory)
        originalFilename = try c.decodeIfPresent(String.self, forKey: .originalFilename) ?? ""
        let decodedRelative = try c.decodeIfPresent(String.self, forKey: .originalRelativePath)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if decodedRelative.isEmpty {
            let fallbackName = URL(fileURLWithPath: originalFilename).lastPathComponent
            originalRelativePath = fallbackName.isEmpty ? "" : "Originals/\(fallbackName)"
        } else {
            originalRelativePath = decodedRelative
        }
        originalByteSize = try c.decodeIfPresent(Int.self, forKey: .originalByteSize)
        storageBucket = ShotMetadata.trimmedNonEmpty(try c.decodeIfPresent(String.self, forKey: .storageBucket))
        storagePath = ShotMetadata.trimmedNonEmpty(try c.decodeIfPresent(String.self, forKey: .storagePath))
        checksumSHA256 = ShotMetadata.trimmedNonEmpty(
            try c.decodeIfPresent(String.self, forKey: .checksumSHA256)
                ?? c.decodeIfPresent(String.self, forKey: .checksum_sha256)
        )
        byteSize = try c.decodeIfPresent(Int.self, forKey: .byteSize)
            ?? c.decodeIfPresent(Int.self, forKey: .byte_size)
            ?? originalByteSize
        uploadState = ShotMetadata.normalizedUploadState(
            try c.decodeIfPresent(String.self, forKey: .uploadState)
                ?? c.decodeIfPresent(String.self, forKey: .upload_state)
                ?? (storagePath == nil ? "pending" : "uploaded")
        )
        uploadAttempts = max(
            0,
            try c.decodeIfPresent(Int.self, forKey: .uploadAttempts)
                ?? c.decodeIfPresent(Int.self, forKey: .upload_attempts)
                ?? 0
        )
        lastUploadError = ShotMetadata.trimmedNonEmpty(
            try c.decodeIfPresent(String.self, forKey: .lastUploadError)
                ?? c.decodeIfPresent(String.self, forKey: .last_upload_error)
        )
        stampedFilename = try c.decodeIfPresent(String.self, forKey: .stampedFilename)
        let decodedStampedRelative = try c.decodeIfPresent(String.self, forKey: .stampedRelativePath)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if decodedStampedRelative.isEmpty, let stampedFilename {
            let fallbackName = URL(fileURLWithPath: stampedFilename).lastPathComponent
            stampedRelativePath = fallbackName.isEmpty ? nil : "Stamped/\(fallbackName)"
        } else {
            stampedRelativePath = decodedStampedRelative.isEmpty ? nil : decodedStampedRelative
        }
        captureMode = try c.decodeIfPresent(String.self, forKey: .captureMode)
        lens = try c.decodeIfPresent(String.self, forKey: .lens)
        orientation = try c.decodeIfPresent(String.self, forKey: .orientation)
        let explicitExifOrientation = try c.decodeIfPresent(Int.self, forKey: .exifOrientation)
        exifOrientation = ShotMetadata.validExifOrientation(explicitExifOrientation) ?? ShotMetadata.parseLegacyExifOrientation(orientation)
        latitude = try c.decodeIfPresent(Double.self, forKey: .latitude)
        longitude = try c.decodeIfPresent(Double.self, forKey: .longitude)
        accuracyMeters = try c.decodeIfPresent(Double.self, forKey: .accuracyMeters)
        imageWidth = try c.decodeIfPresent(Int.self, forKey: .imageWidth)
        imageHeight = try c.decodeIfPresent(Int.self, forKey: .imageHeight)
        lifecycleState = try ShotMetadata.decodeLifecycleState(from: c)
        retiredAt = try c.decodeIfPresent(Date.self, forKey: .retiredAt)
        retiredReason = ShotMetadata.trimmedNonEmpty(try c.decodeIfPresent(String.self, forKey: .retiredReason))
        retiredByUserID = try c.decodeIfPresent(UUID.self, forKey: .retiredByUserID)
        supersededByShotID = try c.decodeIfPresent(UUID.self, forKey: .supersededByShotID)
        supersedesShotID = try c.decodeIfPresent(UUID.self, forKey: .supersedesShotID)
        replacementReason = ShotMetadata.trimmedNonEmpty(try c.decodeIfPresent(String.self, forKey: .replacementReason))
        hiddenFromReports = try c.decodeIfPresent(Bool.self, forKey: .hiddenFromReports)
        hiddenFromGallery = try c.decodeIfPresent(Bool.self, forKey: .hiddenFromGallery)
        lifecycleUpdatedAt = try c.decodeIfPresent(Date.self, forKey: .lifecycleUpdatedAt)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(shotID, forKey: .shotID)
        // Legacy fields propertyID/sessionID are intentionally omitted from new schema output.
        try c.encode(createdAt, forKey: .createdAt)
        try c.encodeIfPresent(ShotMetadata.trimmedNonEmpty(capturedAtLocal), forKey: .capturedAtLocal)
        try c.encode(updatedAt, forKey: .updatedAt)
        try c.encodeIfPresent(capturedByUserID, forKey: .capturedByUserID)
        try c.encodeIfPresent(capturedByUserID, forKey: .capturedByUserId)
        try c.encodeIfPresent(capturedByUserID, forKey: .captured_by_user_id)
        try c.encodeIfPresent(ShotMetadata.trimmedNonEmpty(capturedByEmail), forKey: .capturedByEmail)
        try c.encodeIfPresent(ShotMetadata.trimmedNonEmpty(capturedByEmail), forKey: .captured_by_email)
        try c.encodeIfPresent(uploadedByUserID, forKey: .uploadedByUserID)
        try c.encodeIfPresent(uploadedByUserID, forKey: .uploadedByUserId)
        try c.encodeIfPresent(uploadedByUserID, forKey: .uploaded_by_user_id)
        try c.encodeIfPresent(ShotMetadata.trimmedNonEmpty(uploadedByEmail), forKey: .uploadedByEmail)
        try c.encodeIfPresent(ShotMetadata.trimmedNonEmpty(uploadedByEmail), forKey: .uploaded_by_email)
        try c.encode(building, forKey: .building)
        try c.encode(CanonicalElevation.normalize(elevation) ?? elevation, forKey: .elevation)
        try c.encode(detailType, forKey: .detailType)
        try c.encode(max(1, angleIndex), forKey: .angleIndex)
        let encodedKey = shotKey.trimmingCharacters(in: .whitespacesAndNewlines)
        try c.encode(encodedKey.isEmpty ? ShotMetadata.makeShotKey(building: building, elevation: elevation, detailType: detailType, angleIndex: angleIndex) : encodedKey, forKey: .shotKey)
        try c.encode(shotName, forKey: .shotName)
        try c.encode(isGuided, forKey: .isGuided)
        try c.encode(isFlagged, forKey: .isFlagged)
        try c.encodeIfPresent(issueID, forKey: .issueID)
        try c.encodeIfPresent(issueID, forKey: .issueId)
        try c.encodeIfPresent(ShotMetadata.trimmedNonEmpty(issueStatus), forKey: .issueStatus)
        try c.encodeIfPresent(ShotMetadata.trimmedNonEmpty(currentReason), forKey: .currentReason)
        try c.encodeIfPresent(ShotMetadata.trimmedNonEmpty(propertyName), forKey: .propertyName)
        try c.encodeIfPresent(ShotMetadata.trimmedNonEmpty(captureKind), forKey: .captureKind)
        try c.encodeIfPresent(ShotMetadata.trimmedNonEmpty(firstCaptureKind), forKey: .firstCaptureKind)
        try c.encodeIfPresent(noteText, forKey: .noteText)
        try c.encodeIfPresent(noteCategory, forKey: .noteCategory)
        try c.encode(originalFilename, forKey: .originalFilename)
        try c.encode(originalRelativePath, forKey: .originalRelativePath)
        try c.encodeIfPresent(originalByteSize, forKey: .originalByteSize)
        try c.encodeIfPresent(ShotMetadata.trimmedNonEmpty(storageBucket), forKey: .storageBucket)
        try c.encodeIfPresent(ShotMetadata.trimmedNonEmpty(storagePath), forKey: .storagePath)
        try c.encodeIfPresent(ShotMetadata.trimmedNonEmpty(checksumSHA256), forKey: .checksumSHA256)
        try c.encodeIfPresent(byteSize ?? originalByteSize, forKey: .byteSize)
        try c.encode(ShotMetadata.normalizedUploadState(uploadState), forKey: .uploadState)
        try c.encode(max(0, uploadAttempts), forKey: .uploadAttempts)
        try c.encodeIfPresent(ShotMetadata.trimmedNonEmpty(lastUploadError), forKey: .lastUploadError)
        try c.encodeIfPresent(stampedFilename, forKey: .stampedFilename)
        try c.encodeIfPresent(stampedRelativePath, forKey: .stampedRelativePath)
        try c.encodeIfPresent(captureMode, forKey: .captureMode)
        try c.encodeIfPresent(lens, forKey: .lens)
        try c.encodeIfPresent(ShotMetadata.validExifOrientation(exifOrientation), forKey: .exifOrientation)
        try c.encodeIfPresent(latitude, forKey: .latitude)
        try c.encodeIfPresent(longitude, forKey: .longitude)
        try c.encodeIfPresent(accuracyMeters, forKey: .accuracyMeters)
        try c.encodeIfPresent(imageWidth, forKey: .imageWidth)
        try c.encodeIfPresent(imageHeight, forKey: .imageHeight)
        if lifecycleState != .active {
            try c.encode(lifecycleState, forKey: .lifecycleState)
        }
        try c.encodeIfPresent(retiredAt, forKey: .retiredAt)
        try c.encodeIfPresent(ShotMetadata.trimmedNonEmpty(retiredReason), forKey: .retiredReason)
        try c.encodeIfPresent(retiredByUserID, forKey: .retiredByUserID)
        try c.encodeIfPresent(supersededByShotID, forKey: .supersededByShotID)
        try c.encodeIfPresent(supersedesShotID, forKey: .supersedesShotID)
        try c.encodeIfPresent(ShotMetadata.trimmedNonEmpty(replacementReason), forKey: .replacementReason)
        try c.encodeIfPresent(hiddenFromReports, forKey: .hiddenFromReports)
        try c.encodeIfPresent(hiddenFromGallery, forKey: .hiddenFromGallery)
        try c.encodeIfPresent(lifecycleUpdatedAt, forKey: .lifecycleUpdatedAt)
        try c.encode(logicalShotIdentity, forKey: .logicalShotIdentity)
        try c.encodeIfPresent(ShotMetadata.trimmedNonEmpty(trade), forKey: .trade)
        try c.encodeIfPresent(ShotMetadata.normalizedPriority(priority), forKey: .priority)
    }

    static func makeShotKey(building: String, elevation: String, detailType: String, angleIndex: Int) -> String {
        let normalizedBuilding = normalizeKeyPart(building)
        let normalizedElevation = normalizeKeyPart(CanonicalElevation.normalize(elevation) ?? elevation)
        let normalizedDetailType = normalizeKeyPart(detailType)
        let normalizedAngle = String(max(1, angleIndex))
        return "\(normalizedBuilding)|\(normalizedElevation)|\(normalizedDetailType)|\(normalizedAngle)"
    }

    private static func normalizeKeyPart(_ value: String) -> String {
        value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }

    private var shotName: String {
        let trimmedDetail = detailType.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedDetail.isEmpty {
            return trimmedDetail
        }
        let trimmedKey = shotKey.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedKey
    }

    private var currentReason: String? {
        noteText
    }

    private var propertyName: String? {
        nil
    }

    private static func trimmedNonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func decodeLifecycleState(
        from container: KeyedDecodingContainer<CodingKeys>
    ) throws -> ShotLifecycleState {
        guard let rawValue = try container.decodeIfPresent(String.self, forKey: .lifecycleState)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased(),
              !rawValue.isEmpty else {
            return .active
        }
        return ShotLifecycleState(rawValue: rawValue) ?? .active
    }

    private static func normalizedUploadState(_ value: String?) -> String {
        let trimmed = trimmedNonEmpty(value)?.lowercased()
        switch trimmed {
        case "uploading":
            return "uploading"
        case "uploaded":
            return "uploaded"
        case "failed":
            return "failed"
        default:
            return "pending"
        }
    }

    private static func validExifOrientation(_ value: Int?) -> Int? {
        guard let value, (1...8).contains(value) else { return nil }
        return value
    }

    private static func parseLegacyExifOrientation(_ orientation: String?) -> Int? {
        let trimmed = orientation?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmed.isEmpty else { return nil }
        if let direct = Int(trimmed), (1...8).contains(direct) {
            return direct
        }
        let prefix = "exif:"
        if trimmed.lowercased().hasPrefix(prefix),
           let parsed = Int(trimmed.dropFirst(prefix.count)),
           (1...8).contains(parsed) {
            return parsed
        }
        return nil
    }

    private static func normalizedPriority(_ value: String?) -> String? {
        let trimmed = trimmedNonEmpty(value)
        switch trimmed?.lowercased() {
        case "low":
            return "Low"
        case "medium":
            return "Medium"
        case "high":
            return "High"
        case "critical":
            return "Critical"
        default:
            return nil
        }
    }
}

struct IssueMetadata: Codable, Identifiable, Equatable {
    let issueID: UUID
    var issueStatus: String
    var currentReason: String?
    var previousReason: String?
    var firstSeenAt: Date?
    var firstSeenAtLocal: String?
    var lastSeenAt: Date?
    var lastSeenAtLocal: String?
    var resolvedAt: Date?
    var resolvedAtLocal: String?
    var lastCaptureSessionId: UUID?
    var detailNote: String?
    var shotKey: String?
    var historyEvents: [IssueHistoryEvent]

    var id: UUID { issueID }

    private enum CodingKeys: String, CodingKey {
        case issueID
        case issueId
        case id
        case issueStatus
        case currentReason
        case reason
        case previousReason
        case firstSeenAt
        case firstSeenAtLocal
        case lastSeenAt
        case lastSeenAtLocal
        case resolvedAt
        case resolvedAtLocal
        case lastCaptureSessionId
        case detailNote
        case shotKey
        case historyEvents
        case status
        case statement
        case name
    }

    init(
        issueID: UUID,
        issueStatus: String = "active",
        currentReason: String? = nil,
        previousReason: String? = nil,
        firstSeenAt: Date? = nil,
        firstSeenAtLocal: String? = nil,
        lastSeenAt: Date? = nil,
        lastSeenAtLocal: String? = nil,
        resolvedAt: Date? = nil,
        resolvedAtLocal: String? = nil,
        lastCaptureSessionId: UUID? = nil,
        detailNote: String? = nil,
        shotKey: String? = nil,
        historyEvents: [IssueHistoryEvent] = []
    ) {
        self.issueID = issueID
        self.issueStatus = IssueMetadata.normalizedStatus(issueStatus)
        self.currentReason = IssueMetadata.trimmedNonEmpty(currentReason)
        self.previousReason = IssueMetadata.trimmedNonEmpty(previousReason)
        self.firstSeenAt = firstSeenAt
        self.firstSeenAtLocal = IssueMetadata.trimmedNonEmpty(firstSeenAtLocal)
        self.lastSeenAt = lastSeenAt
        self.lastSeenAtLocal = IssueMetadata.trimmedNonEmpty(lastSeenAtLocal)
        self.resolvedAt = resolvedAt
        self.resolvedAtLocal = IssueMetadata.trimmedNonEmpty(resolvedAtLocal)
        self.lastCaptureSessionId = lastCaptureSessionId
        self.detailNote = IssueMetadata.trimmedNonEmpty(detailNote)
        self.shotKey = IssueMetadata.trimmedNonEmpty(shotKey)
        self.historyEvents = historyEvents.sorted { $0.timestamp < $1.timestamp }
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        issueID = try c.decodeIfPresent(UUID.self, forKey: .issueID)
            ?? c.decodeIfPresent(UUID.self, forKey: .issueId)
            ?? c.decode(UUID.self, forKey: .id)

        if let raw = try c.decodeIfPresent(String.self, forKey: .issueStatus) {
            issueStatus = IssueMetadata.normalizedStatus(raw)
        } else if let raw = try c.decodeIfPresent(String.self, forKey: .status) {
            issueStatus = IssueMetadata.normalizedStatus(raw)
        } else if let legacyStatus = try c.decodeIfPresent(Observation.Status.self, forKey: .status) {
            issueStatus = legacyStatus.issueStatusValue
        } else {
            issueStatus = "active"
        }

        currentReason = IssueMetadata.trimmedNonEmpty(
            try c.decodeIfPresent(String.self, forKey: .currentReason)
                ?? c.decodeIfPresent(String.self, forKey: .reason)
                ?? c.decodeIfPresent(String.self, forKey: .name)
        )
        previousReason = IssueMetadata.trimmedNonEmpty(try c.decodeIfPresent(String.self, forKey: .previousReason))
        firstSeenAt = try c.decodeIfPresent(Date.self, forKey: .firstSeenAt)
        firstSeenAtLocal = IssueMetadata.trimmedNonEmpty(try c.decodeIfPresent(String.self, forKey: .firstSeenAtLocal))
        lastSeenAt = try c.decodeIfPresent(Date.self, forKey: .lastSeenAt)
        lastSeenAtLocal = IssueMetadata.trimmedNonEmpty(try c.decodeIfPresent(String.self, forKey: .lastSeenAtLocal))
        resolvedAt = try c.decodeIfPresent(Date.self, forKey: .resolvedAt)
        resolvedAtLocal = IssueMetadata.trimmedNonEmpty(try c.decodeIfPresent(String.self, forKey: .resolvedAtLocal))
        lastCaptureSessionId = try c.decodeIfPresent(UUID.self, forKey: .lastCaptureSessionId)
        if let note = try c.decodeIfPresent(String.self, forKey: .detailNote) {
            detailNote = IssueMetadata.trimmedNonEmpty(note)
        } else {
            detailNote = IssueMetadata.trimmedNonEmpty(try c.decodeIfPresent(String.self, forKey: .statement))
        }
        shotKey = IssueMetadata.trimmedNonEmpty(try c.decodeIfPresent(String.self, forKey: .shotKey))
        historyEvents = try c.decodeIfPresent([IssueHistoryEvent].self, forKey: .historyEvents) ?? []
        if currentReason == nil {
            currentReason = detailNote
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(issueID, forKey: .issueID)
        try c.encode(issueID, forKey: .issueId)
        try c.encode(issueID, forKey: .id)
        try c.encode(IssueMetadata.normalizedStatus(issueStatus), forKey: .issueStatus)
        try c.encode(IssueMetadata.normalizedStatus(issueStatus), forKey: .status)
        try c.encodeIfPresent(IssueMetadata.trimmedNonEmpty(currentReason), forKey: .currentReason)
        try c.encodeIfPresent(IssueMetadata.trimmedNonEmpty(currentReason), forKey: .reason)
        try c.encodeIfPresent(IssueMetadata.trimmedNonEmpty(issueName), forKey: .name)
        try c.encodeIfPresent(IssueMetadata.trimmedNonEmpty(previousReason), forKey: .previousReason)
        try c.encodeIfPresent(firstSeenAt, forKey: .firstSeenAt)
        try c.encodeIfPresent(IssueMetadata.trimmedNonEmpty(firstSeenAtLocal), forKey: .firstSeenAtLocal)
        try c.encodeIfPresent(lastSeenAt, forKey: .lastSeenAt)
        try c.encodeIfPresent(IssueMetadata.trimmedNonEmpty(lastSeenAtLocal), forKey: .lastSeenAtLocal)
        try c.encodeIfPresent(resolvedAt, forKey: .resolvedAt)
        try c.encodeIfPresent(IssueMetadata.trimmedNonEmpty(resolvedAtLocal), forKey: .resolvedAtLocal)
        try c.encodeIfPresent(lastCaptureSessionId, forKey: .lastCaptureSessionId)
        try c.encodeIfPresent(IssueMetadata.trimmedNonEmpty(detailNote ?? currentReason), forKey: .detailNote)
        try c.encodeIfPresent(IssueMetadata.trimmedNonEmpty(shotKey), forKey: .shotKey)
        try c.encode(historyEvents.sorted { $0.timestamp < $1.timestamp }, forKey: .historyEvents)
    }

    private static func trimmedNonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func normalizedStatus(_ value: String) -> String {
        Observation.Status.status(from: value).issueStatusValue
    }

    private var issueName: String? {
        IssueMetadata.trimmedNonEmpty(currentReason) ?? IssueMetadata.trimmedNonEmpty(detailNote)
    }
}

struct RemoteShotMetadataRecord: Decodable, Equatable {
    let id: UUID
    let orgID: UUID?
    let propertyID: UUID?
    let sessionID: UUID?
    let createdAt: Date?
    let updatedAt: Date?
    let updatedBy: UUID?
    let revision: Int64?
    let deletedAt: Date?
    let building: String?
    let elevation: String?
    let detailType: String?
    let angleIndex: Int?
    let shotKey: String?
    let logicalShotIdentity: String?
    let captureKind: String?
    let firstCaptureKind: String?
    let isGuided: Bool?
    let isFlagged: Bool?
    let issueID: UUID?
    let issueStatus: String?
    let trade: String?
    let reason: String?
    let priority: String?
    let captureMode: String?
    let lens: String?
    let latitude: Double?
    let longitude: Double?
    let accuracyMeters: Double?
    let imageWidth: Int?
    let imageHeight: Int?
    let lifecycleState: ShotLifecycleState
    let retiredAt: Date?
    let retiredReason: String?
    let retiredByUserID: UUID?
    let supersededByShotID: UUID?
    let supersedesShotID: UUID?
    let replacementReason: String?
    let hiddenFromReports: Bool?
    let hiddenFromGallery: Bool?
    let lifecycleUpdatedAt: Date?
    let storageBucket: String?
    let storagePath: String?
    let checksumSHA256: String?
    let byteSize: Int?
    let uploadState: String?
    let uploadAttempts: Int?
    let lastUploadError: String?

    enum CodingKeys: String, CodingKey {
        case id
        case orgID = "org_id"
        case propertyID = "property_id"
        case sessionID = "session_id"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case updatedBy = "updated_by"
        case revision
        case deletedAt = "deleted_at"
        case building
        case elevation
        case detailType = "detail_type"
        case angleIndex = "angle_index"
        case shotKey = "shot_key"
        case logicalShotIdentity = "logical_shot_identity"
        case captureKind = "capture_kind"
        case firstCaptureKind = "first_capture_kind"
        case isGuided = "is_guided"
        case isFlagged = "is_flagged"
        case issueID = "issue_id"
        case issueStatus = "issue_status"
        case trade
        case reason
        case priority
        case captureMode = "capture_mode"
        case lens
        case latitude
        case longitude
        case accuracyMeters = "accuracy_meters"
        case imageWidth = "image_width"
        case imageHeight = "image_height"
        case lifecycleState = "lifecycle_state"
        case retiredAt = "retired_at"
        case retiredReason = "retired_reason"
        case retiredByUserID = "retired_by"
        case supersededByShotID = "superseded_by_shot_id"
        case supersedesShotID = "supersedes_shot_id"
        case replacementReason = "replacement_reason"
        case hiddenFromReports = "hidden_from_reports"
        case hiddenFromGallery = "hidden_from_gallery"
        case lifecycleUpdatedAt = "lifecycle_updated_at"
        case storageBucket = "storage_bucket"
        case storagePath = "storage_path"
        case checksumSHA256 = "checksum_sha256"
        case byteSize = "byte_size"
        case uploadState = "upload_state"
        case uploadAttempts = "upload_attempts"
        case lastUploadError = "last_upload_error"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        orgID = try c.decodeIfPresent(UUID.self, forKey: .orgID)
        propertyID = try c.decodeIfPresent(UUID.self, forKey: .propertyID)
        sessionID = try c.decodeIfPresent(UUID.self, forKey: .sessionID)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt)
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt)
        updatedBy = try c.decodeIfPresent(UUID.self, forKey: .updatedBy)
        revision = try c.decodeIfPresent(Int64.self, forKey: .revision)
        deletedAt = try c.decodeIfPresent(Date.self, forKey: .deletedAt)
        building = try c.decodeIfPresent(String.self, forKey: .building)
        elevation = try c.decodeIfPresent(String.self, forKey: .elevation)
        detailType = try c.decodeIfPresent(String.self, forKey: .detailType)
        angleIndex = try c.decodeIfPresent(Int.self, forKey: .angleIndex)
        shotKey = try c.decodeIfPresent(String.self, forKey: .shotKey)
        logicalShotIdentity = try c.decodeIfPresent(String.self, forKey: .logicalShotIdentity)
        captureKind = try c.decodeIfPresent(String.self, forKey: .captureKind)
        firstCaptureKind = try c.decodeIfPresent(String.self, forKey: .firstCaptureKind)
        isGuided = try c.decodeIfPresent(Bool.self, forKey: .isGuided)
        isFlagged = try c.decodeIfPresent(Bool.self, forKey: .isFlagged)
        issueID = try c.decodeIfPresent(UUID.self, forKey: .issueID)
        issueStatus = try c.decodeIfPresent(String.self, forKey: .issueStatus)
        trade = try c.decodeIfPresent(String.self, forKey: .trade)
        reason = try c.decodeIfPresent(String.self, forKey: .reason)
        priority = try c.decodeIfPresent(String.self, forKey: .priority)
        captureMode = try c.decodeIfPresent(String.self, forKey: .captureMode)
        lens = try c.decodeIfPresent(String.self, forKey: .lens)
        latitude = try c.decodeIfPresent(Double.self, forKey: .latitude)
        longitude = try c.decodeIfPresent(Double.self, forKey: .longitude)
        accuracyMeters = try c.decodeIfPresent(Double.self, forKey: .accuracyMeters)
        imageWidth = try c.decodeIfPresent(Int.self, forKey: .imageWidth)
        imageHeight = try c.decodeIfPresent(Int.self, forKey: .imageHeight)
        lifecycleState = try Self.decodeLifecycleState(from: c)
        retiredAt = try c.decodeIfPresent(Date.self, forKey: .retiredAt)
        retiredReason = Self.trimmedNonEmpty(try c.decodeIfPresent(String.self, forKey: .retiredReason))
        retiredByUserID = try c.decodeIfPresent(UUID.self, forKey: .retiredByUserID)
        supersededByShotID = try c.decodeIfPresent(UUID.self, forKey: .supersededByShotID)
        supersedesShotID = try c.decodeIfPresent(UUID.self, forKey: .supersedesShotID)
        replacementReason = Self.trimmedNonEmpty(try c.decodeIfPresent(String.self, forKey: .replacementReason))
        hiddenFromReports = try c.decodeIfPresent(Bool.self, forKey: .hiddenFromReports)
        hiddenFromGallery = try c.decodeIfPresent(Bool.self, forKey: .hiddenFromGallery)
        lifecycleUpdatedAt = try c.decodeIfPresent(Date.self, forKey: .lifecycleUpdatedAt)
        storageBucket = try c.decodeIfPresent(String.self, forKey: .storageBucket)
        storagePath = try c.decodeIfPresent(String.self, forKey: .storagePath)
        checksumSHA256 = try c.decodeIfPresent(String.self, forKey: .checksumSHA256)
        byteSize = try c.decodeIfPresent(Int.self, forKey: .byteSize)
        uploadState = try c.decodeIfPresent(String.self, forKey: .uploadState)
        uploadAttempts = try c.decodeIfPresent(Int.self, forKey: .uploadAttempts)
        lastUploadError = try c.decodeIfPresent(String.self, forKey: .lastUploadError)
    }

    func merged(withLocal local: ShotMetadata) -> ShotMetadata {
        ShotMetadata(
            shotID: local.shotID,
            propertyID: propertyID ?? local.propertyID,
            sessionID: sessionID ?? local.sessionID,
            createdAt: createdAt ?? local.createdAt,
            capturedAtLocal: local.capturedAtLocal,
            updatedAt: updatedAt ?? local.updatedAt,
            building: Self.trimmedNonEmpty(building) ?? local.building,
            elevation: CanonicalElevation.normalize(elevation) ?? local.elevation,
            detailType: Self.trimmedNonEmpty(detailType) ?? local.detailType,
            angleIndex: angleIndex ?? local.angleIndex,
            trade: Self.trimmedNonEmpty(trade) ?? local.trade,
            priority: Self.trimmedNonEmpty(priority) ?? local.priority,
            shotKey: Self.trimmedNonEmpty(shotKey) ?? local.shotKey,
            isGuided: isGuided ?? local.isGuided,
            isFlagged: isFlagged ?? local.isFlagged,
            issueID: issueID ?? local.issueID,
            issueStatus: Self.trimmedNonEmpty(issueStatus) ?? local.issueStatus,
            captureKind: Self.trimmedNonEmpty(captureKind) ?? local.captureKind,
            firstCaptureKind: Self.trimmedNonEmpty(firstCaptureKind) ?? local.firstCaptureKind,
            noteText: Self.trimmedNonEmpty(reason) ?? local.noteText,
            noteCategory: local.noteCategory,
            originalFilename: local.originalFilename,
            originalRelativePath: local.originalRelativePath,
            originalByteSize: local.originalByteSize,
            storageBucket: Self.trimmedNonEmpty(storageBucket) ?? local.storageBucket,
            storagePath: Self.trimmedNonEmpty(storagePath) ?? local.storagePath,
            checksumSHA256: Self.trimmedNonEmpty(checksumSHA256) ?? local.checksumSHA256,
            byteSize: byteSize ?? local.byteSize,
            uploadState: Self.trimmedNonEmpty(uploadState) ?? local.uploadState,
            uploadAttempts: max(local.uploadAttempts, uploadAttempts ?? local.uploadAttempts),
            lastUploadError: Self.trimmedNonEmpty(lastUploadError) ?? local.lastUploadError,
            stampedFilename: local.stampedFilename,
            stampedRelativePath: local.stampedRelativePath,
            captureMode: Self.trimmedNonEmpty(captureMode) ?? local.captureMode,
            lens: Self.trimmedNonEmpty(lens) ?? local.lens,
            exifOrientation: local.exifOrientation,
            orientation: local.orientation,
            latitude: latitude ?? local.latitude,
            longitude: longitude ?? local.longitude,
            accuracyMeters: accuracyMeters ?? local.accuracyMeters,
            imageWidth: imageWidth ?? local.imageWidth,
            imageHeight: imageHeight ?? local.imageHeight,
            lifecycleState: lifecycleState,
            retiredAt: retiredAt ?? local.retiredAt,
            retiredReason: Self.trimmedNonEmpty(retiredReason) ?? local.retiredReason,
            retiredByUserID: retiredByUserID ?? local.retiredByUserID,
            supersededByShotID: supersededByShotID ?? local.supersededByShotID,
            supersedesShotID: supersedesShotID ?? local.supersedesShotID,
            replacementReason: Self.trimmedNonEmpty(replacementReason) ?? local.replacementReason,
            hiddenFromReports: hiddenFromReports ?? local.hiddenFromReports,
            hiddenFromGallery: hiddenFromGallery ?? local.hiddenFromGallery,
            lifecycleUpdatedAt: lifecycleUpdatedAt ?? local.lifecycleUpdatedAt
        )
    }

    private static func trimmedNonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func decodeLifecycleState(
        from container: KeyedDecodingContainer<CodingKeys>
    ) throws -> ShotLifecycleState {
        guard let rawValue = try container.decodeIfPresent(String.self, forKey: .lifecycleState)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased(),
              !rawValue.isEmpty else {
            return .active
        }
        return ShotLifecycleState(rawValue: rawValue) ?? .active
    }
}

struct Property: Codable, Identifiable, Equatable {
    let id: UUID
    var orgId: UUID?
    var folderId: String?
    var captureProfile: CaptureProfile?
    var clientName: String?
    var clientPhone: String?
    var clientEmail: String?
    var name: String
    var address: String?
    var street: String?
    var city: String?
    var state: String?
    var zip: String?
    var baselineSessionID: UUID?
    var isArchived: Bool
    var deletedAt: Date?
    var createdAt: Date
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        orgId: UUID? = nil,
        folderId: String? = nil,
        captureProfile: CaptureProfile? = nil,
        clientName: String? = nil,
        clientPhone: String? = nil,
        clientEmail: String? = nil,
        name: String,
        address: String? = nil,
        street: String? = nil,
        city: String? = nil,
        state: String? = nil,
        zip: String? = nil,
        baselineSessionID: UUID? = nil,
        isArchived: Bool = false,
        deletedAt: Date? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.orgId = orgId
        self.folderId = folderId?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.captureProfile = captureProfile
        self.clientName = clientName
        self.clientPhone = clientPhone
        self.clientEmail = clientEmail?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.name = name
        self.address = address
        self.street = street?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.city = city?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.state = state?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.zip = zip?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.baselineSessionID = baselineSessionID
        self.isArchived = isArchived
        self.deletedAt = deletedAt
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case orgId
        case folderId
        case captureProfile
        case clientName
        case clientPhone
        case clientEmail
        case name
        case address
        case street
        case city
        case state
        case zip
        case baselineSessionID
        case isArchived
        case deletedAt
        case createdAt
        case updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        orgId = try c.decodeIfPresent(UUID.self, forKey: .orgId)
        folderId = try c.decodeIfPresent(String.self, forKey: .folderId)?.trimmingCharacters(in: .whitespacesAndNewlines)
        captureProfile = try c.decodeIfPresent(CaptureProfile.self, forKey: .captureProfile)
        clientName = try c.decodeIfPresent(String.self, forKey: .clientName)
        clientPhone = try c.decodeIfPresent(String.self, forKey: .clientPhone)
        clientEmail = try c.decodeIfPresent(String.self, forKey: .clientEmail)?.trimmingCharacters(in: .whitespacesAndNewlines)
        name = try c.decode(String.self, forKey: .name)
        address = try c.decodeIfPresent(String.self, forKey: .address)
        street = try c.decodeIfPresent(String.self, forKey: .street)?.trimmingCharacters(in: .whitespacesAndNewlines)
        city = try c.decodeIfPresent(String.self, forKey: .city)?.trimmingCharacters(in: .whitespacesAndNewlines)
        state = try c.decodeIfPresent(String.self, forKey: .state)?.trimmingCharacters(in: .whitespacesAndNewlines)
        zip = try c.decodeIfPresent(String.self, forKey: .zip)?.trimmingCharacters(in: .whitespacesAndNewlines)
        baselineSessionID = try c.decodeIfPresent(UUID.self, forKey: .baselineSessionID)
        isArchived = try c.decodeIfPresent(Bool.self, forKey: .isArchived) ?? false
        deletedAt = try c.decodeIfPresent(Date.self, forKey: .deletedAt)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        updatedAt = try c.decode(Date.self, forKey: .updatedAt)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encodeIfPresent(orgId, forKey: .orgId)
        try c.encodeIfPresent(folderId?.trimmingCharacters(in: .whitespacesAndNewlines), forKey: .folderId)
        try c.encodeIfPresent(captureProfile, forKey: .captureProfile)
        try c.encodeIfPresent(clientName, forKey: .clientName)
        try c.encodeIfPresent(clientPhone, forKey: .clientPhone)
        try c.encodeIfPresent(clientEmail?.trimmingCharacters(in: .whitespacesAndNewlines), forKey: .clientEmail)
        try c.encode(name, forKey: .name)
        try c.encodeIfPresent(address, forKey: .address)
        try c.encodeIfPresent(street?.trimmingCharacters(in: .whitespacesAndNewlines), forKey: .street)
        try c.encodeIfPresent(city?.trimmingCharacters(in: .whitespacesAndNewlines), forKey: .city)
        try c.encodeIfPresent(state?.trimmingCharacters(in: .whitespacesAndNewlines), forKey: .state)
        try c.encodeIfPresent(zip?.trimmingCharacters(in: .whitespacesAndNewlines), forKey: .zip)
        try c.encodeIfPresent(baselineSessionID, forKey: .baselineSessionID)
        try c.encode(isArchived, forKey: .isArchived)
        try c.encodeIfPresent(deletedAt, forKey: .deletedAt)
        try c.encode(createdAt, forKey: .createdAt)
        try c.encode(updatedAt, forKey: .updatedAt)
    }
}

struct Session: Codable, Identifiable, Equatable {
    enum Status: String, Codable {
        case draft
        case completed
    }

    let id: UUID
    let propertyID: UUID
    var sessionType: SessionType
    var fullDocumentationMode: FullDocumentationMode
    var startedAt: Date
    var status: Status
    var endedAt: Date?
    var exportedAt: Date?
    var isSealed: Bool
    var firstDeliveredAt: Date?
    var reExportExpiresAt: Date?
    var notes: String?
    var captureProfile: CaptureProfile?
    var deletedAt: Date?

    init(
        id: UUID = UUID(),
        propertyID: UUID,
        sessionType: SessionType = .fullDocumentation,
        fullDocumentationMode: FullDocumentationMode = .completeCapture,
        startedAt: Date = Date(),
        status: Status = .draft,
        endedAt: Date? = nil,
        exportedAt: Date? = nil,
        isSealed: Bool = false,
        firstDeliveredAt: Date? = nil,
        reExportExpiresAt: Date? = nil,
        notes: String? = nil,
        captureProfile: CaptureProfile? = nil,
        deletedAt: Date? = nil
    ) {
        self.id = id
        self.propertyID = propertyID
        self.sessionType = sessionType
        self.fullDocumentationMode = fullDocumentationMode
        self.startedAt = startedAt
        self.status = status
        self.endedAt = endedAt
        self.exportedAt = exportedAt
        self.isSealed = isSealed
        self.firstDeliveredAt = firstDeliveredAt
        self.reExportExpiresAt = reExportExpiresAt
        self.notes = notes
        self.captureProfile = captureProfile
        self.deletedAt = deletedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case propertyID
        case sessionType
        case session_type
        case fullDocumentationMode
        case startedAt
        case status
        case endedAt
        case exportedAt
        case isSealed
        case firstDeliveredAt
        case reExportExpiresAt
        case notes
        case captureProfile
        case deletedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        propertyID = try c.decode(UUID.self, forKey: .propertyID)
        sessionType = try c.decodeIfPresent(SessionType.self, forKey: .sessionType)
            ?? c.decodeIfPresent(SessionType.self, forKey: .session_type)
            ?? .fullDocumentation
        fullDocumentationMode = try c.decodeIfPresent(FullDocumentationMode.self, forKey: .fullDocumentationMode) ?? .completeCapture
        startedAt = try c.decode(Date.self, forKey: .startedAt)
        endedAt = try c.decodeIfPresent(Date.self, forKey: .endedAt)
        exportedAt = try c.decodeIfPresent(Date.self, forKey: .exportedAt)
        let decodedIsSealed = try c.decodeIfPresent(Bool.self, forKey: .isSealed)
        firstDeliveredAt = try c.decodeIfPresent(Date.self, forKey: .firstDeliveredAt) ?? exportedAt
        if let explicitExpiry = try c.decodeIfPresent(Date.self, forKey: .reExportExpiresAt) {
            reExportExpiresAt = explicitExpiry
        } else if let deliveredAt = firstDeliveredAt {
            reExportExpiresAt = Calendar.current.date(byAdding: .day, value: 7, to: deliveredAt)
        } else {
            reExportExpiresAt = nil
        }
        notes = try c.decodeIfPresent(String.self, forKey: .notes)
        captureProfile = try c.decodeIfPresent(CaptureProfile.self, forKey: .captureProfile)
        deletedAt = try c.decodeIfPresent(Date.self, forKey: .deletedAt)
        if let decodedStatus = try c.decodeIfPresent(Status.self, forKey: .status) {
            status = decodedStatus
        } else {
            // Legacy migration for existing sessions persisted before explicit status existed.
            status = (endedAt == nil) ? .draft : .completed
        }
        isSealed = decodedIsSealed ?? (status == .completed)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(propertyID, forKey: .propertyID)
        try c.encode(sessionType, forKey: .sessionType)
        try c.encode(sessionType, forKey: .session_type)
        try c.encode(fullDocumentationMode, forKey: .fullDocumentationMode)
        try c.encode(startedAt, forKey: .startedAt)
        try c.encode(status, forKey: .status)
        try c.encodeIfPresent(endedAt, forKey: .endedAt)
        try c.encodeIfPresent(exportedAt, forKey: .exportedAt)
        try c.encode(isSealed, forKey: .isSealed)
        try c.encodeIfPresent(firstDeliveredAt, forKey: .firstDeliveredAt)
        try c.encodeIfPresent(reExportExpiresAt, forKey: .reExportExpiresAt)
        try c.encodeIfPresent(notes, forKey: .notes)
        try c.encodeIfPresent(captureProfile, forKey: .captureProfile)
        try c.encodeIfPresent(deletedAt, forKey: .deletedAt)
    }
}

struct CaptureRuntimeContext: Equatable {
    let sessionID: UUID
    let propertyID: UUID
    let sessionType: SessionType
    let startedAt: Date
    let status: Session.Status
    let endedAt: Date?
    let isSealed: Bool
    let captureProfile: CaptureProfile?

    var canCapture: Bool {
        status == .draft && !isSealed
    }

    nonisolated init(session: Session) {
        sessionID = session.id
        propertyID = session.propertyID
        sessionType = session.sessionType
        startedAt = session.startedAt
        status = session.status
        endedAt = session.endedAt
        isSealed = session.isSealed
        captureProfile = session.captureProfile
    }
}

struct ActiveCaptureContext: Codable, Equatable, Identifiable {
    var id: UUID { sessionID }

    let sessionID: UUID
    let propertyID: UUID
    let orgID: UUID?
    let sessionType: SessionType
    var fullDocumentationMode: FullDocumentationMode? = nil
    let ownerUserID: UUID?
    let ownerEmail: String?
    let ownerDeviceID: String?
    let createdAt: Date
    let status: Session.Status
    let statusReason: String?

    var canCapture: Bool {
        status == .draft
    }
}

struct ActiveCaptureTarget: Equatable {
    let propertyID: UUID
    let sessionID: UUID
    let sessionType: SessionType
    let canCapture: Bool
    let startedAt: Date
    let status: Session.Status

    nonisolated init(context: CaptureRuntimeContext) {
        propertyID = context.propertyID
        sessionID = context.sessionID
        sessionType = context.sessionType
        canCapture = context.status == .draft && !context.isSealed
        startedAt = context.startedAt
        status = context.status
    }

    nonisolated init(context: ActiveCaptureContext) {
        propertyID = context.propertyID
        sessionID = context.sessionID
        sessionType = context.sessionType
        canCapture = context.status == .draft
        startedAt = context.createdAt
        status = context.status
    }
}

enum SkipReason: String, Codable, CaseIterable {
    case inaccessible
    case obstructed
    case activeConstruction
    case safetyConcern
    case other

    // Legacy values retained for backwards compatibility with existing saved data.
    case notVisible
    case unsafe
    case blocked
    case notApplicable
}

enum GuidedCheckpointStatus: String, Codable {
    case active
    case retired
}

struct Shot: Codable, Identifiable, Equatable {
    let id: UUID
    var capturedAt: Date
    var imageLocalIdentifier: String?
    var note: String?

    init(
        id: UUID = UUID(),
        capturedAt: Date = Date(),
        imageLocalIdentifier: String? = nil,
        note: String? = nil
    ) {
        self.id = id
        self.capturedAt = capturedAt
        self.imageLocalIdentifier = imageLocalIdentifier
        self.note = note
    }
}

struct GuidedShot: Codable, Identifiable, Equatable {
    // Session scoping removes an older visit's shot. Keep the displayed photo identity.
    var referenceShotID: UUID?
    var noteShotID: UUID { shot?.id ?? referenceShotID ?? id }
    let id: UUID
    var status: GuidedCheckpointStatus
    var title: String
    var building: String?
    var targetElevation: String?
    var detailType: String?
    var angleIndex: Int?
    var referenceImageLocalIdentifier: String?
    var referenceImagePath: String?
    var shot: Shot?
    var isCompleted: Bool
    var skipReason: SkipReason?
    var skipReasonNote: String?
    var skipSessionID: UUID?
    var isRetired: Bool
    var retiredAt: Date?
    var retiredReason: String?
    var retiredInSessionID: UUID?
    var reassignedFromGuidedShotID: UUID?
    var reassignedToGuidedShotID: UUID?
    var reassignedAt: Date?
    var reassignedInSessionID: UUID?
    var labelEditedAt: Date?
    var labelEditedInSessionID: UUID?

    init(
        id: UUID = UUID(),
        status: GuidedCheckpointStatus = .active,
        title: String,
        building: String? = nil,
        targetElevation: String? = nil,
        detailType: String? = nil,
        angleIndex: Int? = nil,
        referenceImageLocalIdentifier: String? = nil,
        referenceImagePath: String? = nil,
        shot: Shot? = nil,
        isCompleted: Bool = false,
        skipReason: SkipReason? = nil,
        skipReasonNote: String? = nil,
        skipSessionID: UUID? = nil,
        isRetired: Bool = false,
        retiredAt: Date? = nil,
        retiredReason: String? = nil,
        retiredInSessionID: UUID? = nil,
        reassignedFromGuidedShotID: UUID? = nil,
        reassignedToGuidedShotID: UUID? = nil,
        reassignedAt: Date? = nil,
        reassignedInSessionID: UUID? = nil,
        labelEditedAt: Date? = nil,
        labelEditedInSessionID: UUID? = nil
    ) {
        self.id = id
        self.status = status
        self.title = title
        self.building = building
        self.targetElevation = targetElevation
        self.detailType = detailType
        self.angleIndex = angleIndex
        self.referenceImageLocalIdentifier = referenceImageLocalIdentifier
        self.referenceImagePath = referenceImagePath
        self.shot = shot
        self.isCompleted = isCompleted
        self.skipReason = skipReason
        self.skipReasonNote = skipReasonNote
        self.skipSessionID = skipSessionID
        self.isRetired = isRetired
        self.retiredAt = retiredAt
        self.retiredReason = retiredReason
        self.retiredInSessionID = retiredInSessionID
        self.reassignedFromGuidedShotID = reassignedFromGuidedShotID
        self.reassignedToGuidedShotID = reassignedToGuidedShotID
        self.reassignedAt = reassignedAt
        self.reassignedInSessionID = reassignedInSessionID
        self.labelEditedAt = labelEditedAt
        self.labelEditedInSessionID = labelEditedInSessionID
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case status
        case title
        case building
        case targetElevation
        case detailType
        case angleIndex
        case referenceImageLocalIdentifier
        case referenceImagePath
        case referenceShotID
        case shot
        case isCompleted
        case skipReason
        case skipReasonNote
        case skipSessionID
        case isRetired
        case retiredAt
        case retiredReason
        case retiredInSessionID
        case reassignedFromGuidedShotID
        case reassignedToGuidedShotID
        case reassignedAt
        case reassignedInSessionID
        case labelEditedAt
        case labelEditedInSessionID
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        status = try c.decodeIfPresent(GuidedCheckpointStatus.self, forKey: .status) ?? .active
        title = try c.decode(String.self, forKey: .title)
        building = try c.decodeIfPresent(String.self, forKey: .building)
        targetElevation = CanonicalElevation.normalize(try c.decodeIfPresent(String.self, forKey: .targetElevation))
        detailType = try c.decodeIfPresent(String.self, forKey: .detailType)
        angleIndex = try c.decodeIfPresent(Int.self, forKey: .angleIndex)
        referenceImageLocalIdentifier = try c.decodeIfPresent(String.self, forKey: .referenceImageLocalIdentifier)
        referenceImagePath = try c.decodeIfPresent(String.self, forKey: .referenceImagePath)
        referenceShotID = try c.decodeIfPresent(UUID.self, forKey: .referenceShotID)
        shot = try c.decodeIfPresent(Shot.self, forKey: .shot)
        isCompleted = try c.decodeIfPresent(Bool.self, forKey: .isCompleted) ?? false
        skipReason = try c.decodeIfPresent(SkipReason.self, forKey: .skipReason)
        skipReasonNote = try c.decodeIfPresent(String.self, forKey: .skipReasonNote)
        skipSessionID = try c.decodeIfPresent(UUID.self, forKey: .skipSessionID)
        isRetired = try c.decodeIfPresent(Bool.self, forKey: .isRetired) ?? false
        retiredAt = try c.decodeIfPresent(Date.self, forKey: .retiredAt)
        retiredReason = try c.decodeIfPresent(String.self, forKey: .retiredReason)
        retiredInSessionID = try c.decodeIfPresent(UUID.self, forKey: .retiredInSessionID)
        reassignedFromGuidedShotID = try c.decodeIfPresent(UUID.self, forKey: .reassignedFromGuidedShotID)
        reassignedToGuidedShotID = try c.decodeIfPresent(UUID.self, forKey: .reassignedToGuidedShotID)
        reassignedAt = try c.decodeIfPresent(Date.self, forKey: .reassignedAt)
        reassignedInSessionID = try c.decodeIfPresent(UUID.self, forKey: .reassignedInSessionID)
        labelEditedAt = try c.decodeIfPresent(Date.self, forKey: .labelEditedAt)
        labelEditedInSessionID = try c.decodeIfPresent(UUID.self, forKey: .labelEditedInSessionID)
        if isRetired {
            status = .retired
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(status, forKey: .status)
        try c.encode(title, forKey: .title)
        try c.encodeIfPresent(building, forKey: .building)
        try c.encodeIfPresent(CanonicalElevation.normalize(targetElevation), forKey: .targetElevation)
        try c.encodeIfPresent(detailType, forKey: .detailType)
        try c.encodeIfPresent(angleIndex, forKey: .angleIndex)
        try c.encodeIfPresent(referenceImageLocalIdentifier, forKey: .referenceImageLocalIdentifier)
        try c.encodeIfPresent(referenceImagePath, forKey: .referenceImagePath)
        try c.encodeIfPresent(referenceShotID, forKey: .referenceShotID)
        try c.encodeIfPresent(shot, forKey: .shot)
        try c.encode(isCompleted, forKey: .isCompleted)
        try c.encodeIfPresent(skipReason, forKey: .skipReason)
        try c.encodeIfPresent(skipReasonNote, forKey: .skipReasonNote)
        try c.encodeIfPresent(skipSessionID, forKey: .skipSessionID)
        try c.encode(isRetired, forKey: .isRetired)
        try c.encodeIfPresent(retiredAt, forKey: .retiredAt)
        try c.encodeIfPresent(retiredReason, forKey: .retiredReason)
        try c.encodeIfPresent(retiredInSessionID, forKey: .retiredInSessionID)
        try c.encodeIfPresent(reassignedFromGuidedShotID, forKey: .reassignedFromGuidedShotID)
        try c.encodeIfPresent(reassignedToGuidedShotID, forKey: .reassignedToGuidedShotID)
        try c.encodeIfPresent(reassignedAt, forKey: .reassignedAt)
        try c.encodeIfPresent(reassignedInSessionID, forKey: .reassignedInSessionID)
        try c.encodeIfPresent(labelEditedAt, forKey: .labelEditedAt)
        try c.encodeIfPresent(labelEditedInSessionID, forKey: .labelEditedInSessionID)
    }
}

struct Observation: Codable, Identifiable, Equatable {
    enum Status: String, Codable, CaseIterable {
        case active = "Active"
        case resolutionRequired = "Resolution Required"
        case pendingReview = "Pending Review"
        case resolved = "Resolved"

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            let raw = try container.decode(String.self)
            self = Status.status(from: raw)
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(rawValue)
        }

        nonisolated static func status(from value: String?) -> Status {
            let normalized = (value ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "-", with: "_")
                .replacingOccurrences(of: " ", with: "_")
                .lowercased()
            switch normalized {
            case "resolved":
                return .resolved
            case "resolution_required", "verification_required", "field_verification_required":
                return .resolutionRequired
            case "pending_review", "pending":
                return .pendingReview
            case "rejected", "open", "active":
                return .active
            default:
                return .active
            }
        }

        nonisolated var issueStatusValue: String {
            switch self {
            case .active:
                return "active"
            case .resolutionRequired:
                return "resolution_required"
            case .pendingReview:
                return "pending_review"
            case .resolved:
                return "resolved"
            }
        }

        nonisolated var isActiveFieldWork: Bool {
            self == .active
        }
    }

    let id: UUID
    let propertyID: UUID
    let sessionID: UUID?
    var createdAt: Date
    var updatedAt: Date
    var statement: String
    var status: Status
    var linkedShotID: UUID?
    var resolutionPhotoRef: String?
    var resolutionStatement: String?
    var updatedInSessionID: UUID?
    var resolvedInSessionID: UUID?
    var building: String?
    var targetElevation: String?
    var detailType: String?
    var targetAngleIndex: Int?
    var priority: String?
    var trade: String?
    var currentReason: String?
    var previousReason: String?
    var historyEvents: [ObservationHistoryEvent]
    var updateHistory: [ObservationUpdateEntry]
    var note: String?
    var shots: [Shot]
    var guidedShots: [GuidedShot]

    /// Edit the issue's current wording without changing status or capture provenance.
    @discardableResult
    nonisolated mutating func updateCurrentReason(_ text: String, sessionID: UUID?, at timestamp: Date = Date()) -> Bool {
        let reason = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !reason.isEmpty else { return false }
        let prior = Self.inferredCurrentReason(note: currentReason ?? note, statement: statement)
        guard reason != prior else { return false }
        if let linkedShotID, let index = shots.firstIndex(where: { $0.id == linkedShotID }),
           Self.trimmedNonEmpty(shots[index].note) == nil {
            shots[index].note = prior
        }
        previousReason = linkedShotID.flatMap { id in
            Self.trimmedNonEmpty(shots.first(where: { $0.id == id })?.note)
        } ?? prior
        currentReason = reason
        note = reason
        statement = reason
        updatedAt = timestamp
        historyEvents.append(ObservationHistoryEvent(
            timestamp: timestamp, sessionID: sessionID, kind: .reasonUpdated,
            beforeValue: prior, afterValue: reason, field: "reason"
        ))
        historyEvents.sort { $0.timestamp < $1.timestamp }
        return true
    }

    nonisolated init(
        id: UUID = UUID(),
        propertyID: UUID,
        sessionID: UUID? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        statement: String = "",
        status: Status = .active,
        linkedShotID: UUID? = nil,
        resolutionPhotoRef: String? = nil,
        resolutionStatement: String? = nil,
        updatedInSessionID: UUID? = nil,
        resolvedInSessionID: UUID? = nil,
        building: String? = nil,
        targetElevation: String? = nil,
        detailType: String? = nil,
        targetAngleIndex: Int? = nil,
        priority: String? = nil,
        trade: String? = nil,
        currentReason: String? = nil,
        previousReason: String? = nil,
        historyEvents: [ObservationHistoryEvent] = [],
        updateHistory: [ObservationUpdateEntry] = [],
        note: String? = nil,
        shots: [Shot] = [],
        guidedShots: [GuidedShot] = []
    ) {
        self.id = id
        self.propertyID = propertyID
        self.sessionID = sessionID
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.statement = statement
        self.status = status
        self.linkedShotID = linkedShotID
        self.resolutionPhotoRef = resolutionPhotoRef
        self.resolutionStatement = resolutionStatement
        self.updatedInSessionID = updatedInSessionID
        self.resolvedInSessionID = resolvedInSessionID
        self.building = building
        self.targetElevation = targetElevation
        self.detailType = detailType
        self.targetAngleIndex = targetAngleIndex.map { max(1, $0) }
        self.priority = Observation.normalizedPriority(priority)
        self.trade = Observation.trimmedNonEmpty(trade)
        self.currentReason = Observation.trimmedNonEmpty(currentReason)
        self.previousReason = Observation.trimmedNonEmpty(previousReason)
        self.historyEvents = historyEvents.sorted { $0.timestamp < $1.timestamp }
        self.updateHistory = updateHistory
        self.note = Observation.trimmedNonEmpty(note)
        self.shots = shots
        self.guidedShots = guidedShots
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case propertyID
        case sessionID
        case createdAt
        case updatedAt
        case statement
        case status
        case linkedShotID
        case resolutionPhotoRef
        case resolutionStatement
        case updatedInSessionID
        case resolvedInSessionID
        case building
        case targetElevation
        case detailType
        case targetAngleIndex
        case priority
        case trade
        case currentReason
        case previousReason
        case historyEvents
        case updateHistory
        case note
        case shots
        case guidedShots
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        propertyID = try c.decode(UUID.self, forKey: .propertyID)
        sessionID = try c.decodeIfPresent(UUID.self, forKey: .sessionID)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        updatedAt = try c.decode(Date.self, forKey: .updatedAt)
        statement = try c.decode(String.self, forKey: .statement)
        status = try c.decodeIfPresent(Status.self, forKey: .status) ?? .active
        linkedShotID = try c.decodeIfPresent(UUID.self, forKey: .linkedShotID)
        resolutionPhotoRef = try c.decodeIfPresent(String.self, forKey: .resolutionPhotoRef)
        resolutionStatement = try c.decodeIfPresent(String.self, forKey: .resolutionStatement)
        updatedInSessionID = try c.decodeIfPresent(UUID.self, forKey: .updatedInSessionID)
        resolvedInSessionID = try c.decodeIfPresent(UUID.self, forKey: .resolvedInSessionID)
        building = try c.decodeIfPresent(String.self, forKey: .building)
        targetElevation = CanonicalElevation.normalize(try c.decodeIfPresent(String.self, forKey: .targetElevation))
        detailType = try c.decodeIfPresent(String.self, forKey: .detailType)
        targetAngleIndex = try c.decodeIfPresent(Int.self, forKey: .targetAngleIndex).map { max(1, $0) }
        priority = Observation.normalizedPriority(try c.decodeIfPresent(String.self, forKey: .priority))
        trade = Observation.trimmedNonEmpty(try c.decodeIfPresent(String.self, forKey: .trade))
        let decodedNote = try c.decodeIfPresent(String.self, forKey: .note)
        currentReason = Observation.trimmedNonEmpty(
            try c.decodeIfPresent(String.self, forKey: .currentReason)
        ) ?? Observation.inferredCurrentReason(note: decodedNote, statement: statement)
        previousReason = Observation.trimmedNonEmpty(try c.decodeIfPresent(String.self, forKey: .previousReason))
        note = Observation.trimmedNonEmpty(decodedNote)
        updateHistory = try c.decodeIfPresent([ObservationUpdateEntry].self, forKey: .updateHistory) ?? []
        historyEvents = try c.decodeIfPresent([ObservationHistoryEvent].self, forKey: .historyEvents)
            ?? Observation.legacyHistoryEvents(
                createdAt: createdAt,
                sessionID: sessionID,
                from: updateHistory,
                currentReason: currentReason
            )
        shots = try c.decodeIfPresent([Shot].self, forKey: .shots) ?? []
        guidedShots = try c.decodeIfPresent([GuidedShot].self, forKey: .guidedShots) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(propertyID, forKey: .propertyID)
        try c.encodeIfPresent(sessionID, forKey: .sessionID)
        try c.encode(createdAt, forKey: .createdAt)
        try c.encode(updatedAt, forKey: .updatedAt)
        try c.encode(statement, forKey: .statement)
        try c.encode(status, forKey: .status)
        try c.encodeIfPresent(linkedShotID, forKey: .linkedShotID)
        try c.encodeIfPresent(resolutionPhotoRef, forKey: .resolutionPhotoRef)
        try c.encodeIfPresent(resolutionStatement, forKey: .resolutionStatement)
        try c.encodeIfPresent(updatedInSessionID, forKey: .updatedInSessionID)
        try c.encodeIfPresent(resolvedInSessionID, forKey: .resolvedInSessionID)
        try c.encodeIfPresent(building, forKey: .building)
        try c.encodeIfPresent(CanonicalElevation.normalize(targetElevation), forKey: .targetElevation)
        try c.encodeIfPresent(detailType, forKey: .detailType)
        try c.encodeIfPresent(targetAngleIndex, forKey: .targetAngleIndex)
        try c.encodeIfPresent(Observation.normalizedPriority(priority), forKey: .priority)
        try c.encodeIfPresent(Observation.trimmedNonEmpty(trade), forKey: .trade)
        try c.encodeIfPresent(Observation.trimmedNonEmpty(currentReason), forKey: .currentReason)
        try c.encodeIfPresent(Observation.trimmedNonEmpty(previousReason), forKey: .previousReason)
        try c.encode(historyEvents.sorted { $0.timestamp < $1.timestamp }, forKey: .historyEvents)
        try c.encode(updateHistory, forKey: .updateHistory)
        try c.encodeIfPresent(note, forKey: .note)
        try c.encode(shots, forKey: .shots)
        try c.encode(guidedShots, forKey: .guidedShots)
    }

    nonisolated static func trimmedNonEmpty(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    nonisolated static func inferredCurrentReason(note: String?, statement: String) -> String? {
        trimmedNonEmpty(note) ?? trimmedNonEmpty(statement)
    }

    private nonisolated static func normalizedPriority(_ value: String?) -> String? {
        let trimmed = trimmedNonEmpty(value)
        switch trimmed?.lowercased() {
        case "low":
            return "Low"
        case "medium":
            return "Medium"
        case "high":
            return "High"
        case "critical":
            return "Critical"
        default:
            return nil
        }
    }

    private static func legacyHistoryEvents(
        createdAt: Date,
        sessionID: UUID?,
        from updateHistory: [ObservationUpdateEntry],
        currentReason: String?
    ) -> [ObservationHistoryEvent] {
        var events: [ObservationHistoryEvent] = []
        events.append(
            ObservationHistoryEvent(
                timestamp: createdAt,
                sessionID: sessionID,
                kind: .created,
                afterValue: currentReason,
                field: currentReason == nil ? nil : "reason",
                shotID: nil
            )
        )
        events.append(contentsOf: updateHistory.compactMap { entry in
            switch entry.kind {
            case .followUpCapture:
                return ObservationHistoryEvent(
                    timestamp: entry.createdAt,
                    sessionID: nil,
                    kind: .captured,
                    beforeValue: nil,
                    afterValue: nil,
                    field: nil,
                    shotID: entry.shotID
                )
            case .revisedObservation:
                let revised = trimmedNonEmpty(entry.text)
                return ObservationHistoryEvent(
                    timestamp: entry.createdAt,
                    sessionID: nil,
                    kind: .reasonUpdated,
                    beforeValue: nil,
                    afterValue: revised ?? currentReason,
                    field: "reason",
                    shotID: entry.shotID
                )
            }
        })
        return events.sorted { $0.timestamp < $1.timestamp }
    }
}

struct PortalPunchlistOperationalOverlay: Equatable {
    let issueID: UUID?
    let propertyID: UUID
    let status: Observation.Status?
    let reason: String?
    let priority: String?
    let trade: String?
    let updatedAt: Date?
    let shotID: UUID?
    let building: String?
    let targetElevation: String?
    let detailType: String?
    let angleIndex: Int?
    let shotKey: String?
    let locationUpdatedAt: Date?
    let reopensResolved: Bool
    let fieldResolutionOutcome: FieldResolutionOutcome?

    nonisolated init(
        issueID: UUID?,
        propertyID: UUID,
        status: Observation.Status? = nil,
        reason: String? = nil,
        priority: String? = nil,
        trade: String? = nil,
        updatedAt: Date? = nil,
        shotID: UUID? = nil,
        building: String? = nil,
        targetElevation: String? = nil,
        detailType: String? = nil,
        angleIndex: Int? = nil,
        shotKey: String? = nil,
        locationUpdatedAt: Date? = nil,
        reopensResolved: Bool = false,
        fieldResolutionOutcome: FieldResolutionOutcome? = nil
    ) {
        self.issueID = issueID
        self.propertyID = propertyID
        self.status = status
        self.reason = Observation.trimmedNonEmpty(reason)
        self.priority = Observation.normalizedPortalOverlayPriority(priority)
        self.trade = Observation.trimmedNonEmpty(trade)
        self.updatedAt = updatedAt
        self.shotID = shotID
        self.building = Observation.trimmedNonEmpty(building)
        self.targetElevation = CanonicalElevation.normalize(targetElevation)
        self.detailType = Observation.trimmedNonEmpty(detailType)
        self.angleIndex = angleIndex.map { max(1, $0) }
        self.shotKey = Observation.trimmedNonEmpty(shotKey)
        self.locationUpdatedAt = locationUpdatedAt
        self.reopensResolved = reopensResolved
        self.fieldResolutionOutcome = fieldResolutionOutcome
    }
}

extension Observation {
    nonisolated static func normalizedPortalOverlayPriority(_ value: String?) -> String? {
        normalizedPriority(value)
    }
}

struct ObservationUpdateEntry: Codable, Identifiable, Equatable {
    enum Kind: String, Codable {
        case followUpCapture
        case revisedObservation
    }

    let id: UUID
    let createdAt: Date
    var kind: Kind
    var text: String?
    var shotID: UUID?

    init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        kind: Kind,
        text: String? = nil,
        shotID: UUID? = nil
    ) {
        self.id = id
        self.createdAt = createdAt
        self.kind = kind
        self.text = text
        self.shotID = shotID
    }
}

struct ObservationHistoryEvent: Codable, Identifiable, Equatable {
    enum Kind: String, Codable {
        case created
        case captured
        case retake
        case reclassified
        case resolved
        case pendingReview = "pending_review"
        case reopened
        case reasonUpdated = "reason_updated"
        case titleUpdated = "title_updated"
    }

    let id: UUID
    let timestamp: Date
    var sessionID: UUID?
    var kind: Kind
    var beforeValue: String?
    var afterValue: String?
    var field: String?
    var shotID: UUID?

    init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        sessionID: UUID? = nil,
        kind: Kind,
        beforeValue: String? = nil,
        afterValue: String? = nil,
        field: String? = nil,
        shotID: UUID? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.sessionID = sessionID
        self.kind = kind
        self.beforeValue = Observation.trimmedNonEmpty(beforeValue)
        self.afterValue = Observation.trimmedNonEmpty(afterValue)
        self.field = Observation.trimmedNonEmpty(field)
        self.shotID = shotID
    }
}

struct IssueHistoryEvent: Codable, Identifiable, Equatable {
    let id: UUID
    let timestamp: Date
    var sessionId: UUID?
    var type: String
    var details: [String: String]

    init(
        id: UUID = UUID(),
        timestamp: Date,
        sessionId: UUID?,
        type: String,
        details: [String: String] = [:]
    ) {
        self.id = id
        self.timestamp = timestamp
        self.sessionId = sessionId
        self.type = type
        self.details = details
    }
}

struct ReportAsset: Identifiable, Equatable {
    let localIdentifier: String
    let fileURL: URL
    let creationDate: Date?
    let pixelWidth: Int
    let pixelHeight: Int
    let originalFilename: String

    var id: String { localIdentifier }
}

extension ReportAsset {
    static func lastByLocalIdentifier(in assets: [ReportAsset]) -> [String: ReportAsset] {
        assets.reduce(into: [:]) { result, asset in
            result[asset.localIdentifier] = asset
        }
    }
}
