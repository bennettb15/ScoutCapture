import Foundation

/// Server-backed status and occupancy for property entry, drafts, and export.
/// Presentation, authorization, and local cache decisions stay with callers.
protocol PropertyStatusRepository {
    func terminalDrafts(orgID: UUID, drafts: [DraftIdentity]) async throws -> [TerminalDraft]
    func claimCaptureLease(propertyID: UUID, deviceID: String, deviceLabel: String) async throws -> CaptureLeaseSnapshot
    func renewCaptureLease(deviceID: String, generation: Int64) async throws -> Bool
    func releaseCaptureLease(deviceID: String, generation: Int64) async throws -> Bool
    func rebuild(propertyID: UUID, reason: String) async throws -> PropertyStatusSnapshot
    func statuses(orgID: UUID, propertyIDs: [UUID]) async throws -> [PropertyStatusSnapshot]
    func status(propertyID: UUID) async throws -> PropertyStatusSnapshot?
    func upsertOccupancy(_ occupancy: PropertyOccupancyWrite) async throws
    func deleteOccupancy(orgID: UUID, propertyID: UUID) async throws
    func occupancy(orgID: UUID, propertyID: UUID) async throws -> PropertyOccupancySnapshot?
    func occupancies(orgID: UUID) async throws -> [PropertyOccupancySnapshot]
    func entryStatus(propertyID: UUID, sessionID: UUID?, deviceID: String) async throws -> PropertyEntrySnapshot?
    func releaseStaleLock(propertyID: UUID) async throws -> String
    func discardSavedDraft(propertyID: UUID, sessionID: UUID, deviceID: String) async throws -> PropertyStatusSnapshot
    func releaseLocalDraft(propertyID: UUID, sessionID: UUID, deviceID: String) async throws -> PropertyStatusSnapshot
    func transition(_ operation: PropertyStatusTransition, propertyID: UUID,
        sessionID: UUID?, deviceID: String, reason: String) async throws -> PropertyStatusSnapshot?
}

struct CaptureLeaseSnapshot: Decodable, Equatable {
    let granted: Bool
    let generation: Int64
    let ownerDeviceID: String?
    let ownerDeviceLabel: String?
    let expiresAt: Date?

    enum CodingKeys: String, CodingKey {
        case granted, generation
        case ownerDeviceID = "owner_device_id"
        case ownerDeviceLabel = "owner_device_label"
        case expiresAt = "expires_at"
    }
}

enum CaptureLeaseError: LocalizedError {
    case unavailable
    var errorDescription: String? { "Capture checkout is unavailable. Connect and try again." }
}

extension PropertyStatusRepository {
    func terminalDrafts(orgID: UUID, drafts: [DraftIdentity]) async throws -> [TerminalDraft] { [] }
    func discardSavedDraft(propertyID: UUID, sessionID: UUID, deviceID: String) async throws -> PropertyStatusSnapshot {
        throw CaptureLeaseError.unavailable
    }
    func claimCaptureLease(propertyID: UUID, deviceID: String, deviceLabel: String) async throws -> CaptureLeaseSnapshot {
        throw CaptureLeaseError.unavailable
    }
    func renewCaptureLease(deviceID: String, generation: Int64) async throws -> Bool {
        throw CaptureLeaseError.unavailable
    }
    func releaseCaptureLease(deviceID: String, generation: Int64) async throws -> Bool {
        throw CaptureLeaseError.unavailable
    }
}

enum PropertyStatusPhase: String, Codable, CaseIterable, Equatable {
    case idle
    case occupied
    case draft
    case pendingExport = "pending_export"
    case exported
}

struct PropertyStatusSnapshot: Decodable, Equatable, Identifiable {
    var id: UUID { propertyID }

    let propertyID: UUID
    let orgID: UUID
    let status: PropertyStatusPhase
    let activeSessionID: UUID?
    let draftSessionID: UUID?
    let pendingExportSessionID: UUID?
    let lastExportedSessionID: UUID?
    let ownerUserID: UUID?
    let ownerDeviceID: String?
    let heartbeatAt: Date?
    let updatedAt: Date
    let updatedBy: UUID?
    let statusReason: String?
    let revision: Int64

    enum CodingKeys: String, CodingKey {
        case propertyID = "property_id"
        case orgID = "org_id"
        case status
        case activeSessionID = "active_session_id"
        case draftSessionID = "draft_session_id"
        case pendingExportSessionID = "pending_export_session_id"
        case lastExportedSessionID = "last_exported_session_id"
        case ownerUserID = "owner_user_id"
        case ownerDeviceID = "owner_device_id"
        case heartbeatAt = "heartbeat_at"
        case updatedAt = "updated_at"
        case updatedBy = "updated_by"
        case statusReason = "status_reason"
        case revision
    }

    init(
        propertyID: UUID,
        orgID: UUID,
        status: PropertyStatusPhase,
        activeSessionID: UUID?,
        draftSessionID: UUID?,
        pendingExportSessionID: UUID?,
        lastExportedSessionID: UUID?,
        ownerUserID: UUID?,
        ownerDeviceID: String?,
        heartbeatAt: Date?,
        updatedAt: Date,
        updatedBy: UUID?,
        statusReason: String?,
        revision: Int64
    ) {
        self.propertyID = propertyID
        self.orgID = orgID
        self.status = status
        self.activeSessionID = activeSessionID
        self.draftSessionID = draftSessionID
        self.pendingExportSessionID = pendingExportSessionID
        self.lastExportedSessionID = lastExportedSessionID
        self.ownerUserID = ownerUserID
        self.ownerDeviceID = ownerDeviceID
        self.heartbeatAt = heartbeatAt
        self.updatedAt = updatedAt
        self.updatedBy = updatedBy
        self.statusReason = statusReason
        self.revision = revision
    }

    var ownerDiagnosticSummary: String {
        "user=\(ownerUserID?.uuidString ?? "nil"),device=\(ownerDeviceID ?? "nil")"
    }

    var sessionIDDiagnosticSummary: String {
        [
            "active=\(activeSessionID?.uuidString ?? "nil")",
            "draft=\(draftSessionID?.uuidString ?? "nil")",
            "pending_export=\(pendingExportSessionID?.uuidString ?? "nil")",
            "last_exported=\(lastExportedSessionID?.uuidString ?? "nil")"
        ].joined(separator: ",")
    }
}

enum PropertyEntryState: String, Decodable, Equatable {
    case unlockedAndClaimed = "unlocked_and_claimed"
    case lockedByCurrentUser = "locked_by_current_user"
    case lockedByOtherUser = "locked_by_other_user"
    case staleClaimable = "stale_claimable"
    case pendingExport = "pending_export"
    case unknownRequiresFallback = "unknown_requires_fallback"
}

struct PropertyEntrySnapshot: Decodable, Equatable {
    let entryState: PropertyEntryState
    let propertyID: UUID
    let lockSessionID: UUID?
    let lockedByUserID: UUID?
    let lockedByEmail: String?
    let lockedByDeviceID: String?
    let lockedAt: Date?
    let updatedAt: Date?
    let serverTimestamp: Date?
    let lockAgeSeconds: Int?
    let requiresFallback: Bool
    let reason: String?

    enum CodingKeys: String, CodingKey {
        case entryState = "entry_state"
        case propertyID = "property_id"
        case lockSessionID = "lock_session_id"
        case lockedByUserID = "locked_by_user_id"
        case lockedByEmail = "locked_by_email"
        case lockedByDeviceID = "locked_by_device_id"
        case lockedAt = "locked_at"
        case updatedAt = "updated_at"
        case serverTimestamp = "server_timestamp"
        case lockAgeSeconds = "lock_age_seconds"
        case requiresFallback = "requires_fallback"
        case reason
    }
}

struct PropertyOccupancyWrite: Codable {
    let propertyID: UUID
    let orgID: UUID
    let occupiedByUserID: UUID?
    let occupiedByDeviceID: String?
    let occupiedAt: String?
    let updatedBy: UUID?

    enum CodingKeys: String, CodingKey {
        case propertyID = "property_id"
        case orgID = "org_id"
        case occupiedByUserID = "occupied_by_user_id"
        case occupiedByDeviceID = "occupied_by_device_id"
        case occupiedAt = "occupied_at"
        case updatedBy = "updated_by"
    }
}

struct PropertyOccupancySnapshot: Decodable {
    let propertyID: UUID
    let orgID: UUID
    let occupiedByUserID: UUID?
    let occupiedByDeviceID: String?
    let occupiedAt: String?

    enum CodingKeys: String, CodingKey {
        case propertyID = "property_id"
        case orgID = "org_id"
        case occupiedByUserID = "occupied_by_user_id"
        case occupiedByDeviceID = "occupied_by_device_id"
        case occupiedAt = "occupied_at"
    }
}

enum PropertyStatusTransition: String {
    case claim = "claim"
    case heartbeat = "heartbeat"
    case promoteDraft = "promote_draft"
    case promoteLocalDraft = "promote_local_draft"
    case pendingExport = "pending_export"
    case exported = "exported"
    case release = "release"

    var requiresSessionID: Bool {
        switch self {
        case .claim, .promoteDraft, .promoteLocalDraft, .pendingExport, .exported:
            return true
        case .heartbeat, .release:
            return false
        }
    }
}

enum PropertyStatusRepositoryError: LocalizedError {
    case missingSessionID
    case missingResult
    var errorDescription: String? {
        switch self {
        case .missingSessionID: "Property status transition requires a session ID."
        case .missingResult: "Property status transition returned no record."
        }
    }
}
