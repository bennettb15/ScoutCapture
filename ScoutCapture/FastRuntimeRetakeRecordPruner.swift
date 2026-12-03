import Foundation

struct FastRuntimeIssueRetakePruneRequest: Sendable {
    let metadataURL: URL
    let propertyID: UUID
    let sessionID: UUID
    let issueID: UUID
    let keepingShotID: UUID
}

/// Removes superseded local capture records after a retake.
protocol FastRuntimeRetakeRecordPruning: Sendable {
    @discardableResult func pruneIssue(_ request: FastRuntimeIssueRetakePruneRequest) -> Bool
}

struct LocalFastRuntimeRetakeRecordPruner: FastRuntimeRetakeRecordPruning {
    func pruneIssue(_ request: FastRuntimeIssueRetakePruneRequest) -> Bool {
        guard let data = try? Data(contentsOf: request.metadataURL) else { return false }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard var shots = try? decoder.decode([FastRuntimeShotRecord].self, from: data) else {
            return false
        }
        let originalCount = shots.count
        shots.removeAll { shot in
            shot.id != request.keepingShotID &&
                shot.propertyID == request.propertyID &&
                shot.sessionID == request.sessionID &&
                shot.metadataContext?.isFlagged == true &&
                shot.metadataContext?.issueID == request.issueID
        }
        guard shots.count != originalCount else { return false }

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let updated = try? encoder.encode(shots) else { return false }
        do {
            try updated.write(to: request.metadataURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }
}
