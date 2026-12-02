import Foundation

/// The camera can replace draft exit without changing its End-sheet UI.
@MainActor
protocol FastLaneDraftExitServing {
    func close(
        context: ActiveCaptureContext,
        storageRoot: URL?,
        photoCount: Int,
        metadata: AppState.FastRuntimeCaptureMetadataContext?
    ) async -> AppState.FastRuntimePrototypeCloseResult
}

/// Adapts the current local checkpoint, cloud claim, and occupancy workflow.
@MainActor
struct AppStateFastLaneDraftExitService: FastLaneDraftExitServing {
    let appState: AppState

    func close(
        context: ActiveCaptureContext,
        storageRoot: URL?,
        photoCount: Int,
        metadata: AppState.FastRuntimeCaptureMetadataContext?
    ) async -> AppState.FastRuntimePrototypeCloseResult {
        await appState.closeFastRuntimePrototypePreview(
            context: context,
            tempStorageRoot: storageRoot,
            capturedPhotoCount: photoCount,
            lastMetadataContext: metadata
        )
    }
}
