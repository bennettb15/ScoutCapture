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
