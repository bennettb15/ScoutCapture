import Foundation

struct PortalPunchlistOverlayApplyResult: Equatable {
    let appliedCount: Int
    let skippedNoMatchCount: Int
    let skippedAmbiguousCount: Int
    let skippedResolvedCount: Int

    var didApply: Bool { appliedCount > 0 }
}

/// Applies website issue updates to local observation records.
protocol PortalPunchlistOverlayApplying: Sendable {
    func apply(propertyID: UUID, overlays: [PortalPunchlistOperationalOverlay]) throws -> PortalPunchlistOverlayApplyResult
}

struct LocalPortalPunchlistOverlayApplier: PortalPunchlistOverlayApplying, @unchecked Sendable {
    let store: LocalStore

    func apply(propertyID: UUID, overlays: [PortalPunchlistOperationalOverlay]) throws -> PortalPunchlistOverlayApplyResult {
        try store.performFileIOSync {
            try store.applyPortalPunchlistOperationalOverlays(propertyID: propertyID, overlays: overlays)
        }
    }
}
