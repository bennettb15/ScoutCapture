import Foundation

/// The Active Issues UI depends on this boundary, not on AppState or a note store.
@MainActor
protocol IssueNotesServing {
    func load(
        observations: [Observation],
        angleIndexByIssueID: [UUID: Int]
    ) async -> [UUID: [PortalPunchlistNote]]

    func add(_ text: String, to observation: Observation) throws -> PortalPunchlistNote
}

/// App composition adapter. AppState retains authorization, offline queuing,
/// cloud replay, and reconciliation until those feature services are extracted.
@MainActor
struct AppStateIssueNotesService: IssueNotesServing {
    let appState: AppState
    let propertyID: () -> UUID?

    func load(
        observations: [Observation],
        angleIndexByIssueID: [UUID: Int]
    ) async -> [UUID: [PortalPunchlistNote]] {
        guard let propertyID = propertyID(),
              let organizationID = appState.activeOrganizationID else {
            return [:]
        }
        return await appState.fetchPortalPunchlistNotes(
            propertyID: propertyID,
            activeOrganizationID: organizationID,
            observations: observations,
            angleIndexByIssueID: angleIndexByIssueID
        )
    }

    func add(_ text: String, to observation: Observation) throws -> PortalPunchlistNote {
        try appState.addAppIssueNote(text, to: observation)
    }
}

@MainActor
struct GuidedNotesService {
    let appState: AppState
    let propertyID: UUID
    let sessionID: UUID

    func retryPendingNotes() async {
        await appState.retryPendingNotes(source: "app_issue_note_guided_open")
    }

    func load(_ ids: Set<UUID>) async -> [UUID: [PortalPunchlistNote]] {
        await appState.guidedPhotoNotes(propertyID: propertyID, shotIDs: ids)
    }

    func add(_ text: String, shotID: UUID) throws -> PortalPunchlistNote {
        try appState.enqueueNote(text, propertyID: propertyID, sessionID: sessionID,
                                 targetID: shotID, guidedPhoto: true)
    }
}
