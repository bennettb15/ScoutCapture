import Foundation

enum FastLaneProjectedReferenceSource {
    case guided(GuidedShot)
    case issue(Observation)
}

struct FastLaneProjectedReferenceItem {
    let asset: ReportAsset
    let source: FastLaneProjectedReferenceSource
}

/// Builds the Previous gallery's carried-forward references independently of
/// the camera view and of any particular local/cloud path resolver.
protocol FastLaneProjectedReferenceGalleryProjecting {
    func project(
        sessionType: SessionType,
        guidedShots: [GuidedShot],
        observations: [Observation],
        guidedReferencePath: (GuidedShot) -> String?,
        issueReferencePath: (Observation) -> String?,
        existingLocalPath: (String?) -> String?,
        belongsToCurrentSession: (String) -> Bool
    ) -> [FastLaneProjectedReferenceItem]
}

struct FastLaneProjectedReferenceGalleryProjector: FastLaneProjectedReferenceGalleryProjecting {
    func project(
        sessionType: SessionType,
        guidedShots: [GuidedShot],
        observations: [Observation],
        guidedReferencePath: (GuidedShot) -> String?,
        issueReferencePath: (Observation) -> String?,
        existingLocalPath: (String?) -> String?,
        belongsToCurrentSession: (String) -> Bool
    ) -> [FastLaneProjectedReferenceItem] {
        var itemsByPath: [String: FastLaneProjectedReferenceItem] = [:]

        func add(path: String?, date: Date, source: FastLaneProjectedReferenceSource) {
            guard let existing = existingLocalPath(path),
                  !belongsToCurrentSession(existing),
                  itemsByPath[existing] == nil else { return }
            let url = URL(fileURLWithPath: existing, isDirectory: false)
            itemsByPath[existing] = FastLaneProjectedReferenceItem(
                asset: ReportAsset(
                    localIdentifier: existing,
                    fileURL: url,
                    creationDate: date,
                    pixelWidth: 0,
                    pixelHeight: 0,
                    originalFilename: url.lastPathComponent
                ),
                source: source
            )
        }

        if sessionType != .punchlistVisit {
            for guidedShot in guidedShots {
                let date = guidedShot.shot?.capturedAt
                    ?? guidedShot.labelEditedAt
                    ?? guidedShot.reassignedAt
                    ?? .distantPast
                add(
                    path: guidedReferencePath(guidedShot),
                    date: date,
                    source: .guided(guidedShot)
                )
            }
        }

        for observation in observations where observation.status == .active {
            let source = FastLaneProjectedReferenceSource.issue(observation)
            if let reference = issueReferencePath(observation) {
                add(path: reference, date: observation.updatedAt, source: source)
            } else if let latest = observation.shots.sorted(by: { lhs, rhs in
                if lhs.capturedAt != rhs.capturedAt { return lhs.capturedAt > rhs.capturedAt }
                return lhs.id.uuidString < rhs.id.uuidString
            }).first(where: { existingLocalPath($0.imageLocalIdentifier) != nil }) {
                add(path: latest.imageLocalIdentifier, date: latest.capturedAt, source: source)
            }
        }

        return itemsByPath.values.sorted { lhs, rhs in
            let lhsDate = lhs.asset.creationDate ?? .distantPast
            let rhsDate = rhs.asset.creationDate ?? .distantPast
            if lhsDate != rhsDate { return lhsDate < rhsDate }
            return lhs.asset.localIdentifier < rhs.asset.localIdentifier
        }
    }
}
