import Foundation
import Supabase

protocol GalleryReferenceReading {
    func verifiedGalleryReferences(propertyID: UUID) async throws -> GalleryOnlyReferences
}

extension SupabasePropertyStatusRepository: GalleryReferenceReading {
    func verifiedGalleryReferences(propertyID: UUID) async throws -> GalleryOnlyReferences {
        let entries: [String: UUID] = try await client.rpc("verified_gallery_photo_ids",
            params: ["pid": propertyID.uuidString]).execute().value
        return GalleryOnlyReferences(propertyID: propertyID, visits: entries)
    }
}

/// A recovery receipt names a specific photo and visit, never a whole angle.
/// Keep the receipt offline for subsequent local checklist reads.
struct GalleryOnlyReferences: Sendable {
    let propertyID: UUID
    let visits: [String: UUID]

    private static func key(_ propertyID: UUID) -> String {
        "gallery.verifiedReferences." + propertyID.uuidString
    }

    static func cached(_ propertyID: UUID) -> Self {
        let values = UserDefaults.standard.dictionary(forKey: key(propertyID)) as? [String: String] ?? [:]
        return Self(propertyID: propertyID, visits: values.compactMapValues(UUID.init(uuidString:)))
    }

    func cache() {
        UserDefaults.standard.set(visits.mapValues(\.uuidString), forKey: Self.key(propertyID))
    }

    private func recoveredPhoto(_ task: GuidedShot, excluding sessionID: UUID?) -> UUID? {
        guard !visits.isEmpty else { return nil }
        let id = task.noteShotID
        guard let visit = visits[id.uuidString.lowercased()], visit != sessionID else { return nil }
        // A stable task ID can be reused for a new photo. Require matching
        // source, property and photo before ignoring a historical reference.
        let suffix = "/properties/\(propertyID)/sessions/\(visit)/originals/\(id).jpg".lowercased()
        guard let path = task.referenceImagePath ?? task.referenceImageLocalIdentifier,
              path.lowercased().hasSuffix(suffix) else { return nil }
        return id
    }

    func operationalRows(_ rows: [GuidedShot]) -> [GuidedShot] {
        guard !visits.isEmpty else { return rows }
        return rows.filter { recoveredPhoto($0, excluding: nil) == nil }
    }

    func draft(_ source: SessionMetadata, hasLocalOriginal: (ShotMetadata) -> Bool) -> SessionMetadata {
        guard source.propertyID == propertyID, source.status == .draft, !visits.isEmpty else { return source }
        let prior = Set(source.guidedShots.compactMap { recoveredPhoto($0, excluding: source.sessionID) })
        guard !prior.isEmpty else { return source }
        let protected = Set(source.shots.filter {
            prior.contains($0.shotID) && (hasLocalOriginal($0) || $0.isFlagged || $0.issueID != nil ||
                DraftCheckpointPolicy.isCurrentSessionCloudShot($0, sessionID: source.sessionID))
        }.map(\.shotID))
        var result = source
        result.shots.removeAll { prior.contains($0.shotID) && !protected.contains($0.shotID) }
        result.guidedShots.removeAll {
            guard let id = recoveredPhoto($0, excluding: source.sessionID) else { return false }
            return !protected.contains(id)
        }
        return result
    }
}
