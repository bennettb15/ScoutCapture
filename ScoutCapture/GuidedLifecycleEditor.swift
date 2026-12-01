import Foundation

protocol GuidedLifecycleEditing {
    func retire(
        propertyID: UUID,
        sessionID: UUID,
        guidedShotID: UUID,
        reason: String,
        at date: Date
    ) throws -> Bool

    func restore(
        propertyID: UUID,
        sessionID: UUID,
        guidedShotID: UUID,
        at date: Date
    ) throws -> Bool
}

struct GuidedLifecycleEditor: GuidedLifecycleEditing {
    let repository: any GuidedShotRepository

    func retire(
        propertyID: UUID,
        sessionID: UUID,
        guidedShotID: UUID,
        reason: String,
        at date: Date
    ) throws -> Bool {
        let trimmedReason = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedReason.isEmpty else { return false }
        var rows = try repository.fetch(propertyID: propertyID)
        guard let index = rows.firstIndex(where: { $0.id == guidedShotID }) else { return false }
        rows[index].status = .retired
        rows[index].isRetired = true
        rows[index].retiredAt = date
        rows[index].retiredReason = trimmedReason
        rows[index].retiredInSessionID = sessionID
        rows[index].skipReason = nil
        rows[index].skipReasonNote = nil
        rows[index].skipSessionID = nil
        try repository.save(rows, propertyID: propertyID)
        return true
    }

    func restore(
        propertyID: UUID,
        sessionID: UUID,
        guidedShotID: UUID,
        at date: Date
    ) throws -> Bool {
        var rows = try repository.fetch(propertyID: propertyID)
        guard let index = rows.firstIndex(where: { $0.id == guidedShotID }) else { return false }
        rows[index].status = .active
        rows[index].isRetired = false
        rows[index].retiredAt = nil
        rows[index].retiredReason = nil
        rows[index].retiredInSessionID = nil
        rows[index].reassignedAt = date
        rows[index].reassignedInSessionID = sessionID
        try repository.save(rows, propertyID: propertyID)
        return true
    }
}
