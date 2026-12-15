import Foundation

struct FastLanePreviousGalleryGroup {
    let assets: [ReportAsset]
    let metadata: [String: FastLaneGalleryMetadata]
    let requests: [FastLaneMediaRestoreRequest]
    let shotIDByAssetID: [String: UUID]
    let guidedShotIDByAssetID: [String: UUID]

    init(
        assets: [ReportAsset],
        metadata: [String: FastLaneGalleryMetadata],
        requests: [FastLaneMediaRestoreRequest],
        shotIDByAssetID: [String: UUID] = [:],
        guidedShotIDByAssetID: [String: UUID] = [:]
    ) {
        self.assets = assets
        self.metadata = metadata
        self.requests = requests
        self.shotIDByAssetID = shotIDByAssetID
        self.guidedShotIDByAssetID = guidedShotIDByAssetID
    }
}

/// A successful server read decides which completed Guided photo owns each
/// angle. Keep non-Guided photos for the separate Active Issues selection.
struct FastLanePreviousGalleryCanonicalGuidedFilter {
    func filter(
        _ group: FastLanePreviousGalleryGroup,
        allowedShotIDs: Set<UUID>?
    ) -> FastLanePreviousGalleryGroup {
        guard let allowedShotIDs else { return group }
        let removed = Set(group.guidedShotIDByAssetID.values.filter { !allowedShotIDs.contains($0) })
        let assets = group.assets.filter { asset in
            group.guidedShotIDByAssetID[asset.localIdentifier].map(allowedShotIDs.contains) ?? true
        }
        let paths = Set(assets.map(\.localIdentifier))
        return FastLanePreviousGalleryGroup(
            assets: assets,
            metadata: group.metadata.filter { paths.contains($0.key) },
            requests: group.requests.filter { !removed.contains($0.shotID) },
            shotIDByAssetID: group.shotIDByAssetID.filter { paths.contains($0.key) },
            guidedShotIDByAssetID: group.guidedShotIDByAssetID.filter { paths.contains($0.key) }
        )
    }
}

/// Combines completed-session photos with carried-forward references without
/// making the camera view own duplicate and ordering policy.
protocol FastLanePreviousGalleryMerging {
    func merge(
        primary: FastLanePreviousGalleryGroup,
        fallback: FastLanePreviousGalleryGroup
    ) -> FastLanePreviousGalleryGroup
}

struct FastLanePreviousGalleryMerger: FastLanePreviousGalleryMerging {
    func merge(
        primary: FastLanePreviousGalleryGroup,
        fallback: FastLanePreviousGalleryGroup
    ) -> FastLanePreviousGalleryGroup {
        // A carried-forward reference can point to the same shot in a
        // different session folder. Prefer the completed-session asset so
        // Previous displays each photo once.
        var assetsByPath = ReportAsset.lastByLocalIdentifier(in: primary.assets)
        var metadata = primary.metadata
        var shotIDByAssetID = primary.shotIDByAssetID
        var knownShotIDs = Set(primary.shotIDByAssetID.values)
        for asset in fallback.assets {
            guard assetsByPath[asset.localIdentifier] == nil else { continue }
            let shotID = fallback.shotIDByAssetID[asset.localIdentifier]
            guard shotID.map({ !knownShotIDs.contains($0) }) ?? true else { continue }
            assetsByPath[asset.localIdentifier] = asset
            metadata[asset.localIdentifier] = fallback.metadata[asset.localIdentifier]
            if let shotID {
                shotIDByAssetID[asset.localIdentifier] = shotID
                knownShotIDs.insert(shotID)
            }
        }
        let assets = assetsByPath.values.sorted { lhs, rhs in
            let lhsDate = lhs.creationDate ?? .distantPast
            let rhsDate = rhs.creationDate ?? .distantPast
            if lhsDate != rhsDate { return lhsDate < rhsDate }
            return lhs.localIdentifier < rhs.localIdentifier
        }
        return FastLanePreviousGalleryGroup(
            assets: assets,
            metadata: metadata,
            requests: primary.requests + fallback.requests,
            shotIDByAssetID: shotIDByAssetID,
            guidedShotIDByAssetID: primary.guidedShotIDByAssetID.merging(
                fallback.guidedShotIDByAssetID,
                uniquingKeysWith: { first, _ in first }
            )
        )
    }
}
