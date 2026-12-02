import Foundation

enum FastLaneCompletionEvent: Equatable {
    case uploading
    case uploaded
    case complete
    case failed(String)
}

struct FastLaneCompletionValidation {
    let isValid: Bool
    let failureMessage: String?
    let shots: [AppState.FastRuntimeCompleteDryRunShotSummary]
}

struct FastLaneCompletionUpload {
    let success: Bool
    let errorMessage: String?
    let serverCompletedSnapshotID: UUID?
}

struct FastLaneCompletionHandoff {
    let success: Bool
    let errorMessage: String?
    let snapshotID: UUID?
    let snapshotPath: String?
}

@MainActor
protocol FastLaneCompletionBackend {
    func validate(
        context: ActiveCaptureContext, storageRoot: URL?, photoCount: Int
    ) async -> FastLaneCompletionValidation
    func prepare(
        context: ActiveCaptureContext, storageRoot: URL?,
        shots: [AppState.FastRuntimeCompleteDryRunShotSummary]
    ) async -> Bool
    func markUploading(context: ActiveCaptureContext)
    func upload(
        context: ActiveCaptureContext, storageRoot: URL?, photoCount: Int
    ) async -> FastLaneCompletionUpload
    func markFailed(context: ActiveCaptureContext, message: String)
    func handoff(propertyID: UUID, sessionType: SessionType) async -> FastLaneCompletionHandoff
    func acceptHandoff(
        context: ActiveCaptureContext, snapshotID: UUID?, snapshotPath: String?
    ) async -> Bool
}

@MainActor
protocol FastLaneCompletionServing {
    func complete(
        context: ActiveCaptureContext,
        storageRoot: URL?,
        photoCount: Int,
        onEvent: @escaping @MainActor (FastLaneCompletionEvent) -> Void
    ) async
}

@MainActor
struct FastLaneCompletionService: FastLaneCompletionServing {
    let backend: any FastLaneCompletionBackend

    func complete(
        context: ActiveCaptureContext,
        storageRoot: URL?,
        photoCount: Int,
        onEvent: @escaping @MainActor (FastLaneCompletionEvent) -> Void
    ) async {
        let validation = await backend.validate(
            context: context, storageRoot: storageRoot, photoCount: photoCount
        )
        guard validation.isValid else {
            onEvent(.failed(validation.failureMessage ?? "Could not validate saved photos."))
            return
        }
        guard await backend.prepare(
            context: context, storageRoot: storageRoot, shots: validation.shots
        ) else {
            onEvent(.failed("Could not save the completion state. Your photos are still on this device; try Complete again."))
            return
        }

        backend.markUploading(context: context)
        onEvent(.uploading)
        let upload = await backend.upload(
            context: context, storageRoot: storageRoot, photoCount: photoCount
        )
        guard upload.success else {
            let message = upload.errorMessage ?? "Upload failed. Please try again."
            backend.markFailed(context: context, message: message)
            onEvent(.failed(message))
            return
        }
        onEvent(.uploaded)

        if let snapshotID = upload.serverCompletedSnapshotID {
            let released = await backend.acceptHandoff(
                context: context, snapshotID: snapshotID, snapshotPath: nil
            )
            onEvent(released ? .complete : .failed(
                "The cloud accepted the upload, but the property did not release. Please retry from the saved draft."
            ))
            return
        }

        let handoff = await backend.handoff(
            propertyID: context.propertyID, sessionType: context.sessionType
        )
        guard handoff.success else {
            let message = handoff.errorMessage ?? "Report handoff failed. Please try again."
            backend.markFailed(context: context, message: message)
            onEvent(.failed(message))
            return
        }
        let released = await backend.acceptHandoff(
            context: context,
            snapshotID: handoff.snapshotID,
            snapshotPath: handoff.snapshotPath
        )
        guard released else {
            let message = "Report handoff was accepted, but the property did not release. Please retry from the saved draft."
            backend.markFailed(context: context, message: message)
            onEvent(.failed(message))
            return
        }
        onEvent(.complete)
    }
}

@MainActor
struct AppStateFastLaneCompletionBackend: FastLaneCompletionBackend {
    let appState: AppState

    func validate(
        context: ActiveCaptureContext, storageRoot: URL?, photoCount: Int
    ) async -> FastLaneCompletionValidation {
        let result = await appState.runFastRuntimeCompleteDryRun(
            context: context, storageRoot: storageRoot, capturedPhotoCount: photoCount
        )
        let failure = result.missingFields.first.map { "Missing \($0)." } ??
            result.corruptMetadataMessage ?? result.warnings.first
        return FastLaneCompletionValidation(
            isValid: result.isValid, failureMessage: failure, shots: result.shots
        )
    }

    func prepare(
        context: ActiveCaptureContext, storageRoot: URL?,
        shots: [AppState.FastRuntimeCompleteDryRunShotSummary]
    ) async -> Bool {
        appState.prepareFastRuntimeCompletion(
            context: context, storageRoot: storageRoot, shots: shots
        )
    }

    func markUploading(context: ActiveCaptureContext) {
        appState.markFastRuntimeCompletionUploading(context: context)
    }

    func upload(
        context: ActiveCaptureContext, storageRoot: URL?, photoCount: Int
    ) async -> FastLaneCompletionUpload {
        let result = await appState.runFastRuntimeCompleteUpload(
            context: context, storageRoot: storageRoot, capturedPhotoCount: photoCount
        )
        return FastLaneCompletionUpload(
            success: result.success,
            errorMessage: result.errorMessage,
            serverCompletedSnapshotID: result.serverCompletedSnapshotID
        )
    }

    func markFailed(context: ActiveCaptureContext, message: String) {
        appState.markFastRuntimeCompletionFailed(context: context, message: message)
    }

    func handoff(propertyID: UUID, sessionType: SessionType) async -> FastLaneCompletionHandoff {
        let result = await appState.runFastRuntimeReportHandoff(
            propertyID: propertyID, sessionType: sessionType
        )
        return FastLaneCompletionHandoff(
            success: result.success,
            errorMessage: result.errorMessage,
            snapshotID: result.snapshotID,
            snapshotPath: result.snapshotPath
        )
    }

    func acceptHandoff(
        context: ActiveCaptureContext, snapshotID: UUID?, snapshotPath: String?
    ) async -> Bool {
        await appState.markFastRuntimeCompletionHandoffAccepted(
            context: context, snapshotID: snapshotID, snapshotPath: snapshotPath
        )
    }
}
