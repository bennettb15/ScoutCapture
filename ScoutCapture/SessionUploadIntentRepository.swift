import Foundation

struct SessionUploadIntent {
    let organizationID: UUID
    let propertyID: UUID
    let sessionID: UUID
    let sessionType: SessionType
    let reportMode: String
    let expectedShotCount: Int
    let currentShotIDs: [UUID]
}

protocol SessionUploadIntentRepository {
    func register(_ intent: SessionUploadIntent) async throws
    func completedSnapshotID(sessionID: UUID) async throws -> UUID?
}
