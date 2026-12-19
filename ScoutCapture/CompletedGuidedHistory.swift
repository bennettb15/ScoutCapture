import Foundation

/// Resolve the last event for each Guided angle before deciding whether it
/// belongs in the checklist. A promotion is neither a task nor a manual retirement.
nonisolated enum CompletedGuidedHistory {
    static func selectedIDs(
        _ shots: [RemoteShotMetadataRecord],
        completedSessionIDs: Set<UUID>,
        includeRetired: Bool
    ) -> Set<UUID>? {
        guard !completedSessionIDs.isEmpty else { return nil }
        let history = shots.filter { row in
            guard row.deletedAt == nil, let visit = row.sessionID,
                  completedSessionIDs.contains(visit) else { return false }
            if isPromotion(row) { return true }
            guard row.isFlagged != true, row.issueID == nil, row.issueStatus == nil,
                  row.isGuided == true || row.reason?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty != false
            else { return false }
            let kind = row.captureKind?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return !["resolved_capture", "follow_up_capture", "reference", "reclassified"].contains(kind)
        }.sorted {
            if ($0.createdAt ?? .distantPast) != ($1.createdAt ?? .distantPast) {
                return ($0.createdAt ?? .distantPast) < ($1.createdAt ?? .distantPast)
            }
            return $0.id.uuidString < $1.id.uuidString
        }

        var slotByCurrentKey: [String: String] = [:]
        var slotByShotID: [UUID: String] = [:]
        var establishedSlots = Set<String>()
        var latestBySlot: [String: UUID] = [:]
        for row in history {
            let promotion = isPromotion(row)
            let linked = row.supersedesShotID.flatMap { slotByShotID[$0] }
            let identity = row.logicalShotIdentity?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let key = row.shotKey?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let fallback = LocalConflictRules.guidedShotIdentityKey(
                building: row.building, elevation: row.elevation,
                detailType: row.detailType, angleIndex: row.angleIndex
            )
            let label = key?.isEmpty == false ? key : (promotion && (row.angleIndex ?? 0) <= 0 ? nil : fallback)
            let original: String
            let current: String
            if promotion {
                // An issue's new classification must not consume another angle.
                // Older rows can have only a predecessor and no usable label.
                let source = identity.flatMap { value -> String? in
                    guard let marker = value.range(of: "|flagged|"),
                          let divider = value[marker.upperBound...].firstIndex(of: "|") else { return nil }
                    let suffix = String(value[value.index(after: divider)...])
                    return suffix.isEmpty ? nil : suffix
                }
                guard let sourceKey = linked ?? source ?? label else { continue }
                original = sourceKey
                current = sourceKey
            } else {
                guard let label else { continue }
                current = label
                original = identity.flatMap { value -> String? in
                    for marker in ["|flagged|no-issue|", "|normal|"] {
                        if let range = value.range(of: marker) {
                            let suffix = String(value[range.upperBound...])
                            if !suffix.isEmpty { return suffix }
                        }
                    }
                    return nil
                } ?? label
            }
            let stable = linked ?? (establishedSlots.contains(original) ? original : nil)
                ?? slotByCurrentKey[original] ?? slotByCurrentKey[current] ?? original
            establishedSlots.insert(stable)
            slotByCurrentKey[current] = stable
            slotByShotID[row.id] = stable
            if promotion {
                latestBySlot.removeValue(forKey: stable)
            } else if row.lifecycleState == .retired {
                latestBySlot[stable] = includeRetired ? row.id : nil
            } else if row.lifecycleState == .active && row.hiddenFromGallery != true {
                latestBySlot[stable] = row.id
            }
        }
        return Set(latestBySlot.values)
    }

    private static func isPromotion(_ row: RemoteShotMetadataRecord) -> Bool {
        row.isGuided == true && (row.isFlagged == true || row.issueID != nil)
    }
}
