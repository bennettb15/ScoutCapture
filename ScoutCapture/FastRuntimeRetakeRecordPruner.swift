import Foundation

struct FastRuntimeIssueRetakePruneRequest: Sendable {
    let metadataURL: URL
    let propertyID: UUID
    let sessionID: UUID
    let issueID: UUID
    let keepingShotID: UUID
}

struct FastRuntimeGuidedRetakePruneRequest: Sendable {
    let metadataURL: URL
    let propertyID: UUID
    let sessionID: UUID
    let keepingShotID: UUID
    let building: String
    let elevation: String
    let detailType: String
    let angleIndex: Int
}

/// Removes superseded local capture records after a retake.
protocol FastRuntimeRetakeRecordPruning: Sendable {
    @discardableResult func pruneIssue(_ request: FastRuntimeIssueRetakePruneRequest) -> Bool
    @discardableResult func pruneGuided(_ request: FastRuntimeGuidedRetakePruneRequest) -> Bool
}

struct LocalFastRuntimeRetakeRecordPruner: FastRuntimeRetakeRecordPruning {
    func pruneIssue(_ request: FastRuntimeIssueRetakePruneRequest) -> Bool {
        prune(at: request.metadataURL) { shot in
            shot.id != request.keepingShotID &&
                shot.propertyID == request.propertyID &&
                shot.sessionID == request.sessionID &&
                shot.metadataContext?.isFlagged == true &&
                shot.metadataContext?.issueID == request.issueID
        }
    }

    func pruneGuided(_ request: FastRuntimeGuidedRetakePruneRequest) -> Bool {
        let building = Self.comparable(request.building)
        let elevation = Self.comparable(CanonicalElevation.normalize(request.elevation) ?? request.elevation)
        let detail = Self.comparable(request.detailType)
        let angle = max(1, request.angleIndex)
        return prune(at: request.metadataURL) { shot in
            guard let metadata = shot.metadataContext else { return false }
            return shot.id != request.keepingShotID &&
                shot.propertyID == request.propertyID &&
                shot.sessionID == request.sessionID &&
                metadata.isGuided == true &&
                metadata.issueID == nil &&
                Self.comparable(metadata.building) == building &&
                Self.comparable(CanonicalElevation.normalize(metadata.elevation) ?? metadata.elevation) == elevation &&
                Self.comparable(metadata.detailType) == detail &&
                max(1, metadata.angleIndex) == angle
        }
    }

    private static func comparable(_ value: String?) -> String {
        (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private func prune(at metadataURL: URL, matching shouldRemove: (FastRuntimeShotRecord) -> Bool) -> Bool {
        guard let data = try? Data(contentsOf: metadataURL) else { return false }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard var shots = try? decoder.decode([FastRuntimeShotRecord].self, from: data) else {
            return false
        }
        let originalCount = shots.count
        shots.removeAll(where: shouldRemove)
        guard shots.count != originalCount else { return false }

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let updated = try? encoder.encode(shots) else { return false }
        do {
            try updated.write(to: metadataURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }
}
