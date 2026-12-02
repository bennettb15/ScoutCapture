import XCTest
@testable import ScoutCapture

@MainActor
final class FastLaneCompletionServiceTests: XCTestCase {
    private final class FakeBackend: FastLaneCompletionBackend {
        var calls: [String] = []
        var validation = FastLaneCompletionValidation(isValid: true, failureMessage: nil, shots: [])
        var prepareSucceeds = true
        var preparedShots: [FastRuntimeCompletionShotSummary]?
        var uploadResult = FastLaneCompletionUpload(
            success: true, errorMessage: nil, serverCompletedSnapshotID: UUID()
        )
        var handoffResult = FastLaneCompletionHandoff(
            success: true, errorMessage: nil, snapshotID: UUID(), snapshotPath: "report/snapshot.json"
        )
        var acceptSucceeds = true
        var acceptedSnapshotID: UUID?
        var acceptedSnapshotPath: String?
        var failedMessage: String?

        func validate(context: ActiveCaptureContext, storageRoot: URL?, photoCount: Int) async -> FastLaneCompletionValidation {
            calls.append("validate")
            return validation
        }
        func prepare(context: ActiveCaptureContext, storageRoot: URL?, shots: [AppState.FastRuntimeCompleteDryRunShotSummary]) async -> Bool {
            calls.append("prepare")
            preparedShots = shots
            return prepareSucceeds
        }
        func markUploading(context: ActiveCaptureContext) { calls.append("markUploading") }
        func upload(context: ActiveCaptureContext, storageRoot: URL?, photoCount: Int) async -> FastLaneCompletionUpload {
            calls.append("upload")
            return uploadResult
        }
        func markFailed(context: ActiveCaptureContext, message: String) {
            calls.append("markFailed")
            failedMessage = message
        }
        func handoff(propertyID: UUID, sessionType: SessionType) async -> FastLaneCompletionHandoff {
            calls.append("handoff")
            return handoffResult
        }
        func acceptHandoff(context: ActiveCaptureContext, snapshotID: UUID?, snapshotPath: String?) async -> Bool {
            calls.append("accept")
            acceptedSnapshotID = snapshotID
            acceptedSnapshotPath = snapshotPath
            return acceptSucceeds
        }
    }

    private func context() -> ActiveCaptureContext {
        ActiveCaptureContext(
            sessionID: UUID(), propertyID: UUID(), orgID: UUID(),
            sessionType: .fullDocumentation, ownerUserID: UUID(), ownerEmail: nil,
            ownerDeviceID: "test-device", createdAt: Date(), status: .draft, statusReason: nil
        )
    }

    private func run(_ backend: FakeBackend) async -> [FastLaneCompletionEvent] {
        var events: [FastLaneCompletionEvent] = []
        await FastLaneCompletionService(backend: backend).complete(
            context: context(), storageRoot: nil, photoCount: 1
        ) { events.append($0) }
        return events
    }

    func testValidatedShotDetailsReachPreparation() async {
        let backend = FakeBackend()
        let shot = FastRuntimeCompletionShotSummary(
            id: UUID(), capturedAt: Date(timeIntervalSince1970: 1_700_000_000),
            captureKind: "captured", captureLocationMode: "Exterior",
            metadataContext: FastRuntimeCaptureMetadata(
                locationMode: "Exterior", building: "B1", elevation: "North",
                detailType: "Overview", angleIndex: 1
            ),
            originalRelativePath: "Originals/photo.jpg",
            resolvedLocalFilePath: "/draft/Originals/photo.jpg",
            metadataLocalFilePath: "/draft/Metadata/photo.json",
            fileExists: true, byteSize: 123
        )
        backend.validation = FastLaneCompletionValidation(
            isValid: true, failureMessage: nil, shots: [shot]
        )

        let events = await run(backend)
        XCTAssertEqual(backend.preparedShots, [shot])
        XCTAssertEqual(events, [.uploading, .uploaded, .complete])
    }

    func testInvalidPhotosStopBeforeCompletionIsPrepared() async {
        let backend = FakeBackend()
        backend.validation = FastLaneCompletionValidation(
            isValid: false, failureMessage: "Missing original.", shots: []
        )
        let events = await run(backend)
        XCTAssertEqual(events, [.failed("Missing original.")])
        XCTAssertEqual(backend.calls, ["validate"])
    }

    func testPrepareFailureKeepsUploadUnstarted() async {
        let backend = FakeBackend()
        backend.prepareSucceeds = false
        let events = await run(backend)
        XCTAssertEqual(events, [.failed("Could not save the completion state. Your photos are still on this device; try Complete again.")])
        XCTAssertEqual(backend.calls, ["validate", "prepare"])
    }

    func testUploadedSnapshotCompletesWithoutSecondReportHandoff() async {
        let backend = FakeBackend()
        let snapshotID = UUID()
        backend.uploadResult = FastLaneCompletionUpload(
            success: true, errorMessage: nil, serverCompletedSnapshotID: snapshotID
        )
        let events = await run(backend)
        XCTAssertEqual(events, [.uploading, .uploaded, .complete])
        XCTAssertEqual(backend.calls, ["validate", "prepare", "markUploading", "upload", "accept"])
        XCTAssertEqual(backend.acceptedSnapshotID, snapshotID)
        XCTAssertNil(backend.acceptedSnapshotPath)
    }

    func testUploadFailureMarksSessionFailedAndSkipsReport() async {
        let backend = FakeBackend()
        backend.uploadResult = FastLaneCompletionUpload(
            success: false, errorMessage: "Network unavailable", serverCompletedSnapshotID: nil
        )
        let events = await run(backend)
        XCTAssertEqual(events, [.uploading, .failed("Network unavailable")])
        XCTAssertEqual(backend.calls, ["validate", "prepare", "markUploading", "upload", "markFailed"])
        XCTAssertEqual(backend.failedMessage, "Network unavailable")
    }

    func testHandoffUsesReportSnapshotWhenUploadHasNoSnapshot() async {
        let backend = FakeBackend()
        backend.uploadResult = FastLaneCompletionUpload(
            success: true, errorMessage: nil, serverCompletedSnapshotID: nil
        )
        let events = await run(backend)
        XCTAssertEqual(events, [.uploading, .uploaded, .complete])
        XCTAssertEqual(backend.calls, ["validate", "prepare", "markUploading", "upload", "handoff", "accept"])
        XCTAssertEqual(backend.acceptedSnapshotPath, "report/snapshot.json")
    }

    func testReportHandoffFailureMarksSessionFailed() async {
        let backend = FakeBackend()
        backend.uploadResult = FastLaneCompletionUpload(
            success: true, errorMessage: nil, serverCompletedSnapshotID: nil
        )
        backend.handoffResult = FastLaneCompletionHandoff(
            success: false, errorMessage: "Report worker unavailable",
            snapshotID: nil, snapshotPath: nil
        )
        let events = await run(backend)
        XCTAssertEqual(events, [.uploading, .uploaded, .failed("Report worker unavailable")])
        XCTAssertEqual(backend.calls, ["validate", "prepare", "markUploading", "upload", "handoff", "markFailed"])
        XCTAssertEqual(backend.failedMessage, "Report worker unavailable")
    }

    func testDirectSnapshotReleaseFailureDoesNotStartAnotherHandoff() async {
        let backend = FakeBackend()
        backend.acceptSucceeds = false
        let events = await run(backend)
        XCTAssertEqual(events, [.uploading, .uploaded, .failed(
            "The cloud accepted the upload, but the property did not release. Please retry from the saved draft."
        )])
        XCTAssertEqual(backend.calls, ["validate", "prepare", "markUploading", "upload", "accept"])
    }

    func testReportReleaseFailureMarksSessionFailed() async {
        let backend = FakeBackend()
        backend.uploadResult = FastLaneCompletionUpload(
            success: true, errorMessage: nil, serverCompletedSnapshotID: nil
        )
        backend.acceptSucceeds = false
        let events = await run(backend)
        let message = "Report handoff was accepted, but the property did not release. Please retry from the saved draft."
        XCTAssertEqual(events, [.uploading, .uploaded, .failed(message)])
        XCTAssertEqual(backend.calls.last, "markFailed")
        XCTAssertEqual(backend.failedMessage, message)
    }
}
