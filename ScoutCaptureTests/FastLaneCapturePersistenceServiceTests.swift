import XCTest
@testable import ScoutCapture

@MainActor
final class FastLaneCapturePersistenceServiceTests: XCTestCase {
    private final class FakeBackend: FastLaneCapturePersistenceBackend {
        var calls: [String] = []
        var saveSucceeds = true
        var savedMetadata: AppState.FastRuntimeCaptureMetadataContext?
        var savedRoot: URL?
        var projectedGuidedID: UUID?
        var uploadedShotID: UUID?
        let shot: AppState.FastRuntimePrototypeShotRecord

        init(shot: AppState.FastRuntimePrototypeShotRecord) { self.shot = shot }

        func save(
            data: Data,
            context: ActiveCaptureContext,
            capturedAt: Date,
            storageRoot: URL?,
            metadata: AppState.FastRuntimeCaptureMetadataContext
        ) async -> AppState.FastRuntimePrototypeCaptureSaveResult {
            calls.append("save")
            savedMetadata = metadata
            savedRoot = storageRoot
            return AppState.FastRuntimePrototypeCaptureSaveResult(
                success: saveSucceeds,
                shot: saveSucceeds ? shot : nil,
                storageRoot: storageRoot,
                errorMessage: saveSucceeds ? nil : "disk full",
                timings: AppState.FastRuntimePrototypeCaptureTimings(
                    storageMilliseconds: 1,
                    fileWriteMilliseconds: 2,
                    metadataMilliseconds: 3,
                    totalMilliseconds: 6
                )
            )
        }

        func project(
            context: ActiveCaptureContext,
            shot: AppState.FastRuntimePrototypeShotRecord,
            guidedID: UUID?
        ) -> AppState.FastRuntimeCaptureProjectionTimings {
            calls.append("project")
            XCTAssertEqual(shot.id, self.shot.id)
            projectedGuidedID = guidedID
            return AppState.FastRuntimeCaptureProjectionTimings(
                guidedMilliseconds: 1,
                flaggedMilliseconds: 2,
                sessionMetadataMilliseconds: 3
            )
        }

        func uploadOriginal(
            context: ActiveCaptureContext,
            shot: AppState.FastRuntimePrototypeShotRecord
        ) async {
            calls.append("upload")
            uploadedShotID = shot.id
        }
    }

    private func fixture() -> (ActiveCaptureContext, AppState.FastRuntimePrototypeShotRecord) {
        let context = ActiveCaptureContext(
            sessionID: UUID(), propertyID: UUID(), orgID: UUID(),
            sessionType: .fullDocumentation, ownerUserID: UUID(), ownerEmail: nil,
            ownerDeviceID: "test-device", createdAt: Date(), status: .draft, statusReason: nil
        )
        let shot = AppState.FastRuntimePrototypeShotRecord(
            id: UUID(), sessionID: context.sessionID, propertyID: context.propertyID,
            orgID: context.orgID, sessionType: context.sessionType,
            capturedAt: Date(), localFilePath: "/test/photo.jpg",
            originalRelativePath: "Originals/photo.jpg", captureKind: "captured",
            firstCaptureKind: "captured", captureLocationMode: "Exterior",
            metadataContext: nil
        )
        return (context, shot)
    }

    private func metadata() -> AppState.FastRuntimeCaptureMetadataContext {
        AppState.FastRuntimeCaptureMetadataContext(
            locationMode: "Exterior", building: "B1", elevation: "North",
            detailType: "Overview", angleIndex: 1
        )
    }

    func testBoundaryMetadataKeepsSavedJSONAndAngleRules() throws {
        let metadata = FastRuntimeCaptureMetadata(
            captureProfile: " RESIDENTIAL ", locationMode: " exterior ",
            building: " B1 ", elevation: " North ", detailType: " Overview ",
            priority: " medium ", angleIndex: 0
        )
        XCTAssertEqual(metadata.captureProfile, "residential")
        XCTAssertEqual(metadata.locationMode, "Exterior")
        XCTAssertEqual(metadata.priority, "Medium")
        XCTAssertEqual(metadata.shotKey, "b1|north|overview|1")

        let reclassified = metadata.reclassified(
            building: "B1", elevation: "South", detailType: "Sidewalk", angleIndex: 2
        )
        XCTAssertEqual(reclassified.shotKey, "b1|south|sidewalk|2")
        let data = try JSONEncoder().encode(reclassified)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object["shotKey"] as? String, "b1|south|sidewalk|2")
        XCTAssertEqual(try JSONDecoder().decode(FastRuntimeCaptureMetadata.self, from: data), reclassified)
    }

    func testShotRecordKeepsDurableJSONFieldsAndLegacyAlias() throws {
        let (context, original) = fixture()
        let shot = FastRuntimeShotRecord(
            id: original.id,
            sessionID: context.sessionID,
            propertyID: context.propertyID,
            orgID: context.orgID,
            sessionType: context.sessionType,
            capturedAt: Date(timeIntervalSince1970: 1_700_000_000),
            localFilePath: original.localFilePath,
            originalRelativePath: original.originalRelativePath,
            captureKind: original.captureKind,
            firstCaptureKind: original.firstCaptureKind,
            captureLocationMode: "Exterior",
            metadataContext: metadata()
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(shot)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object["id"] as? String, shot.id.uuidString)
        XCTAssertEqual(object["sessionID"] as? String, context.sessionID.uuidString)
        XCTAssertEqual(object["originalRelativePath"] as? String, "Originals/photo.jpg")
        XCTAssertEqual((object["metadataContext"] as? [String: Any])?["shotKey"] as? String,
                       "b1|north|overview|1")

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        XCTAssertEqual(try decoder.decode(FastRuntimeShotRecord.self, from: data), shot)
        XCTAssertEqual(try decoder.decode(AppState.FastRuntimePrototypeShotRecord.self, from: data), shot)
    }

    func testSuccessfulSaveProjectsOnceAndUploadStaysAfterCameraCleanup() async {
        let (context, shot) = fixture()
        let backend = FakeBackend(shot: shot)
        let service = FastLaneCapturePersistenceService(backend: backend)
        let guidedID = UUID()
        let root = URL(fileURLWithPath: "/test/draft")
        let input = metadata()
        let result = await service.saveAndProject(
            data: Data([1, 2, 3]), context: context, capturedAt: shot.capturedAt,
            storageRoot: root, metadata: input, guidedID: guidedID
        )

        XCTAssertTrue(result.saveResult.success)
        XCTAssertEqual(result.saveResult.shot?.id, shot.id)
        XCTAssertNotNil(result.projectionTimings)
        XCTAssertNotNil(result.projectionFinishedAt)
        XCTAssertEqual(backend.calls, ["save", "project"])
        XCTAssertEqual(backend.savedMetadata, input)
        XCTAssertEqual(backend.savedRoot, root)
        XCTAssertEqual(backend.projectedGuidedID, guidedID)

        await service.uploadOriginal(context: context, shot: shot)
        XCTAssertEqual(backend.calls, ["save", "project", "upload"])
        XCTAssertEqual(backend.uploadedShotID, shot.id)
    }

    func testFailedSaveDoesNotProjectOrStartUpload() async {
        let (context, shot) = fixture()
        let backend = FakeBackend(shot: shot)
        backend.saveSucceeds = false
        let service = FastLaneCapturePersistenceService(backend: backend)
        let result = await service.saveAndProject(
            data: Data([1]), context: context, capturedAt: shot.capturedAt,
            storageRoot: nil, metadata: metadata(), guidedID: nil
        )

        XCTAssertFalse(result.saveResult.success)
        XCTAssertEqual(result.saveResult.errorMessage, "disk full")
        XCTAssertNil(result.projectionTimings)
        XCTAssertNil(result.projectionFinishedAt)
        XCTAssertEqual(backend.calls, ["save"])
    }
}
