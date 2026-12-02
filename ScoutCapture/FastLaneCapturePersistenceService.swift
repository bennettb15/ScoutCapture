import Foundation

/// Saving a shutter image is replaceable without changing camera presentation.
/// The camera still chooses metadata and performs retake cleanup before upload.
@MainActor
protocol FastLaneCapturePersistenceBackend {
    func save(
        data: Data,
        context: ActiveCaptureContext,
        capturedAt: Date,
        storageRoot: URL?,
        metadata: FastRuntimeCaptureMetadata
    ) async -> FastRuntimeCaptureSaveResult

    func project(
        context: ActiveCaptureContext,
        shot: FastRuntimeShotRecord,
        guidedID: UUID?
    ) -> FastRuntimeProjectionTimings

    func uploadOriginal(
        context: ActiveCaptureContext,
        shot: FastRuntimeShotRecord
    ) async
}

struct FastLanePersistedCapture {
    let saveResult: FastRuntimeCaptureSaveResult
    let draftSavedAt: Date
    let projectionFinishedAt: Date?
    let projectionTimings: FastRuntimeProjectionTimings?
}

@MainActor
protocol FastLaneCapturePersisting {
    func saveAndProject(
        data: Data,
        context: ActiveCaptureContext,
        capturedAt: Date,
        storageRoot: URL?,
        metadata: FastRuntimeCaptureMetadata,
        guidedID: UUID?
    ) async -> FastLanePersistedCapture

    func uploadOriginal(
        context: ActiveCaptureContext,
        shot: FastRuntimeShotRecord
    ) async
}

@MainActor
struct FastLaneCapturePersistenceService: FastLaneCapturePersisting {
    let backend: any FastLaneCapturePersistenceBackend

    func saveAndProject(
        data: Data,
        context: ActiveCaptureContext,
        capturedAt: Date,
        storageRoot: URL?,
        metadata: FastRuntimeCaptureMetadata,
        guidedID: UUID?
    ) async -> FastLanePersistedCapture {
        let saveResult = await backend.save(
            data: data,
            context: context,
            capturedAt: capturedAt,
            storageRoot: storageRoot,
            metadata: metadata
        )
        let draftSavedAt = Date()
        guard saveResult.success, let shot = saveResult.shot else {
            return FastLanePersistedCapture(
                saveResult: saveResult,
                draftSavedAt: draftSavedAt,
                projectionFinishedAt: nil,
                projectionTimings: nil
            )
        }
        let timings = backend.project(context: context, shot: shot, guidedID: guidedID)
        return FastLanePersistedCapture(
            saveResult: saveResult,
            draftSavedAt: draftSavedAt,
            projectionFinishedAt: Date(),
            projectionTimings: timings
        )
    }

    func uploadOriginal(
        context: ActiveCaptureContext,
        shot: FastRuntimeShotRecord
    ) async {
        await backend.uploadOriginal(context: context, shot: shot)
    }
}

@MainActor
struct AppStateFastLaneCapturePersistenceBackend: FastLaneCapturePersistenceBackend {
    let appState: AppState

    func save(
        data: Data,
        context: ActiveCaptureContext,
        capturedAt: Date,
        storageRoot: URL?,
        metadata: FastRuntimeCaptureMetadata
    ) async -> FastRuntimeCaptureSaveResult {
        await appState.saveFastRuntimePrototypeCapture(
            data: data,
            context: context,
            capturedAt: capturedAt,
            storageRootOverride: storageRoot,
            metadataContext: metadata
        )
    }

    func project(
        context: ActiveCaptureContext,
        shot: FastRuntimeShotRecord,
        guidedID: UUID?
    ) -> FastRuntimeProjectionTimings {
        appState.projectFastRuntimeCaptureToLocalCameraState(
            context: context,
            shot: shot,
            guidedID: guidedID
        )
    }

    func uploadOriginal(
        context: ActiveCaptureContext,
        shot: FastRuntimeShotRecord
    ) async {
        await appState.uploadFastRuntimeOriginalIfNeeded(context: context, shot: shot)
    }
}
