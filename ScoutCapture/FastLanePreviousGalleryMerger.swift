import Foundation

struct FastLanePreviousGalleryGroup {
    let assets: [ReportAsset]
    let metadata: [String: FastLaneGalleryMetadata]
    let requests: [FastLaneMediaRestoreRequest]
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
        // Session metadata may contain repeated records for one local photo.
        // Keep its last asset and metadata; a projected reference only fills a
        // path the completed session did not already supply.
        var assetsByPath = ReportAsset.lastByLocalIdentifier(in: primary.assets)
        var metadata = primary.metadata
        for asset in fallback.assets where assetsByPath[asset.localIdentifier] == nil {
            assetsByPath[asset.localIdentifier] = asset
            metadata[asset.localIdentifier] = fallback.metadata[asset.localIdentifier]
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
            requests: primary.requests + fallback.requests
        )
    }
}
