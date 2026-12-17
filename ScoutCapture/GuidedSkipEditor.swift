import Foundation

// The checklist's skip state is local draft data. Keep its persistence behind
// a port so the Guided action does not depend on LocalStore's file layout.
protocol GuidedShotRepository {
    func fetch(propertyID: UUID) throws -> [GuidedShot]
    func save(_ shots: [GuidedShot], propertyID: UUID) throws
    func fetchForFastCapture(propertyID: UUID) throws -> [GuidedShot]
    func saveForFastCapture(_ shots: [GuidedShot], propertyID: UUID) throws
    func predecessorShotID(propertyID: UUID, guidedID: UUID) -> UUID?
    func hasRetiredRows(propertyID: UUID) -> Bool
}

extension GuidedShotRepository {
    func fetchForFastCapture(propertyID: UUID) throws -> [GuidedShot] {
        try fetch(propertyID: propertyID)
    }

    func saveForFastCapture(_ shots: [GuidedShot], propertyID: UUID) throws {
        try save(shots, propertyID: propertyID)
    }

    func predecessorShotID(propertyID: UUID, guidedID: UUID) -> UUID? {
        (try? fetchForFastCapture(propertyID: propertyID))?
            .first(where: { $0.id == guidedID })?.shot?.id
    }

    func hasRetiredRows(propertyID: UUID) -> Bool {
        guard let rows = try? fetchForFastCapture(propertyID: propertyID) else { return true }
        return rows.contains { $0.isRetired || $0.status == .retired }
    }
}

struct LocalStoreGuidedShotRepository: GuidedShotRepository {
    let store: LocalStore

    func fetch(propertyID: UUID) throws -> [GuidedShot] {
        try store.fetchGuidedShots(propertyID: propertyID)
    }

    func save(_ shots: [GuidedShot], propertyID: UUID) throws {
        try store.saveGuidedShots(shots, propertyID: propertyID)
    }

    func fetchForFastCapture(propertyID: UUID) throws -> [GuidedShot] {
        try store.fetchGuidedShotsForFastCapture(propertyID: propertyID)
    }

    func saveForFastCapture(_ shots: [GuidedShot], propertyID: UUID) throws {
        try store.saveGuidedShotsForFastCapture(shots, propertyID: propertyID)
    }

    func predecessorShotID(propertyID: UUID, guidedID: UUID) -> UUID? {
        store.guidedPredecessorShotID(propertyID: propertyID, guidedID: guidedID)
    }

    func hasRetiredRows(propertyID: UUID) -> Bool {
        store.hasRetiredGuidedRows(propertyID: propertyID)
    }
}

protocol GuidedSkipEditing {
    func skip(
        propertyID: UUID,
        sessionID: UUID,
        guidedShotID: UUID,
        reason: SkipReason,
        otherNote: String?
    ) throws -> Bool

    func undoSkip(propertyID: UUID, guidedShotID: UUID) throws -> Bool
}

struct GuidedSkipEditor: GuidedSkipEditing {
    let repository: any GuidedShotRepository

    func skip(
        propertyID: UUID,
        sessionID: UUID,
        guidedShotID: UUID,
        reason: SkipReason,
        otherNote: String?
    ) throws -> Bool {
        var shots = try repository.fetch(propertyID: propertyID)
        guard let index = shots.firstIndex(where: { $0.id == guidedShotID }) else { return false }
        shots[index].skipReason = reason
        shots[index].skipReasonNote = reason == .other ? Self.trimmedNonEmpty(otherNote) : nil
        shots[index].skipSessionID = sessionID
        if let photo = shots[index].shot {
            shots[index].referenceShotID = photo.id
        }
        shots[index].shot = nil
        shots[index].isCompleted = false
        try repository.save(shots, propertyID: propertyID)
        return true
    }

    func undoSkip(propertyID: UUID, guidedShotID: UUID) throws -> Bool {
        var shots = try repository.fetch(propertyID: propertyID)
        guard let index = shots.firstIndex(where: { $0.id == guidedShotID }) else { return false }
        shots[index].skipReason = nil
        shots[index].skipReasonNote = nil
        shots[index].skipSessionID = nil
        try repository.save(shots, propertyID: propertyID)
        return true
    }

    private static func trimmedNonEmpty(_ text: String?) -> String? {
        let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }
}
