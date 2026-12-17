import Foundation

enum CaptureDeletionPolicy: Equatable {
    case deleteProperty
    case protected
    case discard(UUID)

    static func resolve(status: PropertyStatusSnapshot?, local: FastRuntimeSavedDraftSummary?,
                        orgID: UUID?, userID: UUID?, deviceID: String, busy: Bool) -> Self {
        guard !busy else { return .protected }
        guard let status else { return local == nil ? .deleteProperty : .protected }
        guard status.pendingExportSessionID == nil, status.orgID == orgID else { return .protected }
        switch status.status {
        case .occupied, .pendingExport:
            return .protected
        case .idle, .exported:
            guard status.draftSessionID == nil,
                  local == nil || local?.sessionID == status.lastExportedSessionID else { return .protected }
            return .deleteProperty
        case .draft:
            guard let local, let userID, !deviceID.isEmpty,
                  local.propertyID == status.propertyID, local.orgID == orgID,
                  local.sessionID == status.draftSessionID,
                  status.activeSessionID == nil || status.activeSessionID == local.sessionID,
                  local.ownerUserID == userID, (status.ownerUserID ?? status.updatedBy) == userID,
                  local.ownerDeviceID == deviceID, status.ownerDeviceID == deviceID else { return .protected }
            return .discard(local.sessionID)
        }
    }
}
