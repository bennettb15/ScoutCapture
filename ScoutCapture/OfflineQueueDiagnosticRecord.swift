import Foundation

struct OfflineQueueDiagnosticRecord: Equatable, Identifiable {
    let id: UUID
    let entityType: String
    let entityID: UUID
    let operation: String
    let status: String
    let attemptCount: Int
    let lastError: String?
    let lastAttemptAt: Date?
    let nextAttemptAt: Date?
    let ageSeconds: TimeInterval?
    let acknowledgedAt: Date?
    let acknowledgedReason: String?
    let acknowledgedClassification: String?
    let acknowledgementSource: String?
}
