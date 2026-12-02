import Foundation

struct FastLaneMediaRestoreRequest: Hashable {
    let propertyID: UUID
    let sessionID: UUID
    let shotID: UUID
    let relativePathOverride: String?
}

enum FastLaneMediaRestoreSource {
    case gallery
    case guidedHistorical
}

@MainActor
protocol FastLaneMediaRestoreBackend {
    func restoreGallery(_ requests: [FastLaneMediaRestoreRequest]) async -> Bool
    func restoreGuidedHistorical(_ requests: [FastLaneMediaRestoreRequest]) async -> Bool
}

/// Lets the camera request missing media without knowing the cloud provider.
@MainActor
protocol FastLaneMediaRestoring {
    func restore(_ requests: [FastLaneMediaRestoreRequest], source: FastLaneMediaRestoreSource) async -> Bool
}

@MainActor
struct FastLaneMediaRestoreService: FastLaneMediaRestoring {
    let backend: any FastLaneMediaRestoreBackend

    func restore(_ requests: [FastLaneMediaRestoreRequest], source: FastLaneMediaRestoreSource) async -> Bool {
        let unique = Array(Set(requests))
        guard !unique.isEmpty else { return false }
        switch source {
        case .gallery:
            return await backend.restoreGallery(unique)
        case .guidedHistorical:
            return await backend.restoreGuidedHistorical(unique)
        }
    }
}

@MainActor
struct AppStateFastLaneMediaRestoreBackend: FastLaneMediaRestoreBackend {
    let appState: AppState

    func restoreGallery(_ requests: [FastLaneMediaRestoreRequest]) async -> Bool {
        await appState.ensureGalleryMediaAvailableForRequests(requests.map(appStateRequest(for:)))
    }

    func restoreGuidedHistorical(_ requests: [FastLaneMediaRestoreRequest]) async -> Bool {
        await appState.ensureGuidedHistoricalMediaAvailableForRequests(requests.map(appStateRequest(for:)))
    }

    private func appStateRequest(for request: FastLaneMediaRestoreRequest) -> AppState.OperationalMediaHydrationRequest {
        AppState.OperationalMediaHydrationRequest(
            propertyID: request.propertyID,
            sessionID: request.sessionID,
            shotID: request.shotID,
            relativePathOverride: request.relativePathOverride
        )
    }
}
