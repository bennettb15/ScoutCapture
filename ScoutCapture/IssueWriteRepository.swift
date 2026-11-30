import Foundation

/// Live issue writes. The app owns access checks, local edits, and offline queueing.
protocol IssueWriteRepository {
    func syncDetails(_ change: IssueDetailsChange) async throws -> Bool
    func addNote(_ note: IssueNoteWrite) async throws -> Bool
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
}
