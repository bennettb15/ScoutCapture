import Foundation

struct FastRuntimeIssueRetakePruneRequest: Sendable {
    let metadataURL: URL
    let propertyID: UUID
    let sessionID: UUID
    let issueID: UUID
    let keepingShotID: UUID
    var durableOriginalsDirectory: URL? = nil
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
    var durableOriginalsDirectory: URL? = nil
}

/// Removes superseded local capture records after a retake.
protocol FastRuntimeRetakeRecordPruning: Sendable {
    @discardableResult func pruneIssue(_ request: FastRuntimeIssueRetakePruneRequest) -> Bool
    @discardableResult func pruneGuided(_ request: FastRuntimeGuidedRetakePruneRequest) -> Bool
}

struct LocalFastRuntimeRetakeRecordPruner: FastRuntimeRetakeRecordPruning {
    func pruneIssue(_ request: FastRuntimeIssueRetakePruneRequest) -> Bool {
        prune(at: request.metadataURL, durableOriginalsDirectory: request.durableOriginalsDirectory) { shot in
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
        return prune(at: request.metadataURL, durableOriginalsDirectory: request.durableOriginalsDirectory) { shot in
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

    private func prune(
        at metadataURL: URL,
        durableOriginalsDirectory: URL?,
        matching shouldRemove: (FastRuntimeShotRecord) -> Bool
    ) -> Bool {
        guard let data = try? Data(contentsOf: metadataURL) else { return false }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard var shots = try? decoder.decode([FastRuntimeShotRecord].self, from: data) else {
            return false
        }
        let discarded = shots.filter(shouldRemove)
        guard !discarded.isEmpty else { return false }
        shots.removeAll(where: shouldRemove)

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let updated = try? encoder.encode(shots) else { return false }
        do {
            try updated.write(to: metadataURL, options: .atomic)
            // The new draft index is durable before its rejected originals are
            // removed. Only delete files inside this session's storage root.
            let metadataFolder = metadataURL.deletingLastPathComponent()
            let root = metadataFolder.lastPathComponent == "Metadata"
                ? metadataFolder.deletingLastPathComponent() : metadataFolder
            let keptPaths = Set(shots.map(\.originalRelativePath))
            for shot in discarded where !keptPaths.contains(shot.originalRelativePath) {
                let relative = shot.originalRelativePath
                guard relative.hasPrefix("Originals/"), !relative.contains("..") else { continue }
                let original = root.appendingPathComponent(relative, isDirectory: false)
                if FileManager.default.fileExists(atPath: original.path) {
                    try? FileManager.default.removeItem(at: original)
                }
                if let durableOriginalsDirectory {
                    let durable = durableOriginalsDirectory.appendingPathComponent(
                        URL(fileURLWithPath: relative).lastPathComponent, isDirectory: false
                    )
                    if FileManager.default.fileExists(atPath: durable.path) {
                        try? FileManager.default.removeItem(at: durable)
                    }
                }
            }
            return true
        } catch {
            return false
        }
    }
}
