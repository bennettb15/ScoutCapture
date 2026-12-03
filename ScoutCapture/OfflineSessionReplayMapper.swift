import Foundation

struct OfflineSessionReplayMapper {
    static func session(
        from payload: QueuedSessionMutationPayload,
        queueItem: OfflineQueuedMutation,
        startedAt: Date?,
        completedAt: Date?,
        fallbackNow: Date
    ) -> Session {
        Session(
            id: queueItem.sessionID ?? queueItem.entityID,
            propertyID: queueItem.propertyID ?? payload.session.propertyID,
            startedAt: startedAt ?? fallbackNow,
            status: Session.Status(rawValue: payload.session.status) ?? .draft,
            endedAt: completedAt,
            exportedAt: nil,
            isSealed: payload.session.status == Session.Status.completed.rawValue,
            captureProfile: CaptureProfile(storedValue: payload.session.captureProfile)
        )
    }

    static func metadata(
        from payload: QueuedSessionMutationPayload,
        session: Session
    ) -> SessionMetadata {
        SessionMetadata(
            schemaVersion: 12,
            propertyID: payload.session.propertyID,
            sessionID: payload.session.id,
            orgID: payload.property.orgID,
            propertyNameAtCapture: payload.property.name,
            propertyNameAtExport: nil,
            captureProfile: payload.session.captureProfile,
            startedAt: session.startedAt,
            endedAt: session.endedAt,
            status: session.status,
            isBaselineSession: false,
            exportedAt: nil,
            isSealed: session.isSealed,
            appVersion: "offline-replay",
            deviceModel: "offline-replay",
            osVersion: "offline-replay",
            shots: [],
            issues: []
        )
    }
}
