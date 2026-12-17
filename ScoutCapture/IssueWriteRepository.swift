import Foundation

/// Live issue writes. The app owns access checks, local edits, and offline queueing.
protocol IssueWriteRepository {
    func syncDetails(_ change: IssueDetailsChange) async throws -> Bool
    func addNote(_ note: IssueNoteWrite) async throws -> Bool
    func insertObservation(_ row: ObservationReplayRow) async throws
    func updateObservationLineage(_ row: ObservationReplayRow) async throws -> ObservationLineageConfirmation?
    func insertObservationUpdate(_ row: ObservationUpdateReplayRow) async throws
    func upsertObservation(_ row: ObservationReplayRow) async throws
    func upsertObservationUpdate(_ row: ObservationUpdateReplayRow) async throws
}

struct IssueDetailsChange: Sendable, Equatable {
    let organizationID: UUID
    let propertyID: UUID
    let issueID: UUID
    let actorID: UUID
    let reason: String
    let priority: String
    let trade: String?
    let previousPriority: String?
    let previousTrade: String?
    let updatedAt: Date
}

struct IssueNoteWrite: Sendable, Equatable {
    let id: UUID
    let organizationID: UUID
    let propertyID: UUID
    let issueID: UUID
    let note: String
    let createdBy: UUID
    let createdAt: Date
    var guidedPhoto = false
}

/// Storage-neutral replay input shared by standard and fast capture paths.
struct ObservationReplayRow: Sendable, Equatable {
    let id: UUID
    let orgID: UUID
    let propertyID: UUID
    let sessionID: UUID
    let shotID: UUID?
    let category: String
    let status: String
    let title: String?
    let detail: String?
    let createdAt: Date
    let updatedAt: Date
    let updatedBy: UUID?
}

struct ObservationUpdateReplayRow: Sendable, Equatable {
    let id: UUID
    let orgID: UUID
    let propertyID: UUID
    let observationID: UUID
    let sessionID: UUID
    let shotID: UUID?
    let updateType: String
    let status: String
    let message: String?
    let note: String?
    let priority: String?
    let trade: String?
    let capturedAt: Date?
    let createdAt: Date
    let updatedAt: Date
    let updatedBy: UUID?
}

struct ObservationLineageConfirmation: Sendable, Equatable {
    let id: UUID
    let orgID: UUID?
    let propertyID: UUID?
    let status: String?
}
