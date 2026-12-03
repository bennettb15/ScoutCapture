import XCTest
import UIKit
import ImageIO
@testable import ScoutCapture

private final class RecordingCapturedShotMetadataWriter: CapturedShotMetadataWriting {
    let store: LocalStore
    private(set) var upsertedShotIDs: [UUID] = []
    private(set) var syncedGuidedShotCounts: [Int] = []
    private(set) var removedOriginalIdentifiers: [[String]] = []

    init(store: LocalStore) { self.store = store }

    func upsertShotMetadata(_ shot: ShotMetadata) throws {
        upsertedShotIDs.append(shot.shotID)
        try store.upsertShotMetadata(shot)
    }

    func persistCapturedShot(
        _ shot: ShotMetadata, propertyID: UUID, sessionID: UUID,
        captureProfile: CaptureProfile, replaceGuidedKey: Bool
    ) throws -> Int {
        upsertedShotIDs.append(shot.shotID)
        return try LocalCapturedShotMetadataWriter(store: store).persistCapturedShot(
            shot, propertyID: propertyID, sessionID: sessionID,
            captureProfile: captureProfile, replaceGuidedKey: replaceGuidedKey
        )
    }

    func appendRestoredShot(_ shot: ShotMetadata, propertyID: UUID, sessionID: UUID) throws {
        try store.upsertShot(propertyID: propertyID, sessionID: sessionID, shot: shot, matchMode: .append)
    }

    func syncGuidedShotsToSessionMetadata(propertyID: UUID, sessionID: UUID, guidedShots: [GuidedShot]) throws {
        syncedGuidedShotCounts.append(guidedShots.count)
        try store.syncGuidedShotsToSessionMetadata(
            propertyID: propertyID, sessionID: sessionID, guidedShots: guidedShots
        )
    }

    func removeShotMetadata(propertyID: UUID, sessionID: UUID, originalFileIdentifiers: [String]) throws {
        removedOriginalIdentifiers.append(originalFileIdentifiers)
        try store.removeShotMetadata(
            propertyID: propertyID, sessionID: sessionID,
            originalFileIdentifiers: originalFileIdentifiers
        )
    }
}

private final class RecordingCameraShotLifecycleStore: ShotLifecycleStoring {
    private(set) var retiredID: UUID?
    private(set) var restoredID: UUID?

    func retireShot(propertyID: UUID, sessionID: UUID, shotID: UUID, reason: String, retiredByUserID: UUID?) throws -> ShotMetadata {
        fatalError("Unused by camera Guided lifecycle test")
    }

    func restoreRetiredShot(propertyID: UUID, sessionID: UUID, shotID: UUID) throws -> ShotMetadata {
        fatalError("Unused by camera Guided lifecycle test")
    }

    func fetchGuidedShots(propertyID: UUID) throws -> [GuidedShot] { [] }

    func retireGuidedShot(propertyID: UUID, sessionID: UUID, guidedShotID: UUID, reason: String, retiredByUserID: UUID?) throws -> GuidedShot {
        retiredID = guidedShotID
        return GuidedShot(id: guidedShotID, status: .retired, title: reason, isRetired: true)
    }

    func restoreRetiredGuidedShot(propertyID: UUID, sessionID: UUID, guidedShotID: UUID) throws -> GuidedShot {
        restoredID = guidedShotID
        return GuidedShot(id: guidedShotID, title: "Restored")
    }
}

private final class RecordingGuidedReferenceImageStore: GuidedReferenceImageStoring {
    private(set) var savedID: UUID?
    private(set) var savedData: Data?

    func saveJPEG(_ data: Data, guidedShotID: UUID) throws -> URL {
        savedID = guidedShotID
        savedData = data
        return URL(fileURLWithPath: "/injected/guided.jpg")
    }
}

@MainActor
final class GuidedSessionDurabilityRecoveryTests: XCTestCase {
    func testGuidedReferenceJPEGUsesStoragePort() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("GuidedReferenceJPEG-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = LocalStore(testStorageRootURL: root)
        let guidedID = UUID()
        let jpeg = Data([0xff, 0xd8, 0xff, 0xd9])

        let saved = try LocalGuidedReferenceImageStore(store: store)
            .saveJPEG(jpeg, guidedShotID: guidedID)
        XCTAssertEqual(saved.lastPathComponent, "\(guidedID.uuidString).jpg")
        XCTAssertEqual(try Data(contentsOf: saved), jpeg)

        let injected = RecordingGuidedReferenceImageStore()
        let app = AppState(
            localStore: store, guidedReferenceImageStore: injected,
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }
        let injectedURL = try app.cameraSaveGuidedReferenceJPEG(jpeg, guidedShotID: guidedID)
        XCTAssertEqual(injectedURL.path, "/injected/guided.jpg")
        XCTAssertEqual(injected.savedID, guidedID)
        XCTAssertEqual(injected.savedData, jpeg)
    }

    func testCameraGuidedLifecycleUsesInjectedStore() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("CameraGuidedLifecycle-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let lifecycle = RecordingCameraShotLifecycleStore()
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            shotLifecycleStore: lifecycle, disableCloudBackupForTests: true
        )
        defer { app.shutdown() }
        let propertyID = UUID()
        let sessionID = UUID()
        let guidedID = UUID()

        let retired = try app.cameraRetireGuidedShot(
            propertyID: propertyID, sessionID: sessionID,
            guidedShotID: guidedID, reason: "duplicate", retiredByUserID: nil
        )
        let restored = try app.cameraRestoreRetiredGuidedShot(
            propertyID: propertyID, sessionID: sessionID, guidedShotID: guidedID
        )

        XCTAssertEqual(lifecycle.retiredID, guidedID)
        XCTAssertEqual(lifecycle.restoredID, guidedID)
        XCTAssertTrue(retired.isRetired)
        XCTAssertFalse(restored.isRetired)
    }

    func testCapturedShotPortPreservesAppendRetakeAndProfile() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("CapturedShotPort-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "CapturedShotPort-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = LocalStore(testStorageRootURL: root)
        let property = try store.createProperty(Property(name: "Captured shot port"))
        let session = Session(propertyID: property.id)
        _ = try store.upsertSession(session)
        try store.ensureSessionMetadata(for: session)
        let writer = RecordingCapturedShotMetadataWriter(store: store)
        let app = AppState(
            localStore: store, userDefaults: defaults,
            capturedShotMetadataWriter: writer, disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        func shot(id: UUID, filename: String) -> ShotMetadata {
            ShotMetadata(
                shotID: id, propertyID: property.id, sessionID: session.id,
                createdAt: Date(), updatedAt: Date(), building: "B1", elevation: "North",
                detailType: "Overview", angleIndex: 1,
                shotKey: ShotMetadata.makeShotKey(building: "B1", elevation: "North", detailType: "Overview", angleIndex: 1),
                isGuided: true, isFlagged: false, issueID: nil, issueStatus: nil,
                noteText: nil, noteCategory: nil, originalFilename: filename,
                originalRelativePath: "Originals/\(filename)", originalByteSize: 1,
                stampedFilename: nil, stampedRelativePath: nil, captureMode: nil,
                lens: nil, exifOrientation: nil, latitude: nil, longitude: nil,
                accuracyMeters: nil, imageWidth: nil, imageHeight: nil
            )
        }

        let first = shot(id: UUID(), filename: "first.jpg")
        XCTAssertEqual(try app.cameraPersistCapturedShot(
            first, propertyID: property.id, sessionID: session.id,
            captureProfile: .residential, replaceGuidedKey: false
        ), 1)
        let replacement = shot(id: UUID(), filename: "replacement.jpg")
        XCTAssertEqual(try app.cameraPersistCapturedShot(
            replacement, propertyID: property.id, sessionID: session.id,
            captureProfile: .commercial, replaceGuidedKey: true
        ), 1)
        let persisted = try store.loadSessionMetadata(propertyID: property.id, sessionID: session.id)
        XCTAssertEqual(persisted.shots.count, 1)
        XCTAssertEqual(persisted.shots.first?.originalFilename, "replacement.jpg")
        XCTAssertEqual(persisted.captureProfile, CaptureProfile.commercial.rawValue)
        XCTAssertEqual(writer.upsertedShotIDs, [first.shotID, replacement.shotID])

        let guided = GuidedShot(title: "North Overview")
        try app.cameraSyncGuidedShotsToSessionMetadata(
            propertyID: property.id, sessionID: session.id, guidedShots: [guided]
        )
        XCTAssertEqual(writer.syncedGuidedShotCounts, [1])
        XCTAssertEqual(
            try store.loadSessionMetadata(propertyID: property.id, sessionID: session.id)
                .guidedShots.map(\.id),
            [guided.id]
        )

        try app.galleryRemoveShotMetadata(
            propertyID: property.id, sessionID: session.id,
            originalFileIdentifiers: ["replacement.jpg"]
        )
        XCTAssertEqual(writer.removedOriginalIdentifiers, [["replacement.jpg"]])
        XCTAssertTrue(
            try store.loadSessionMetadata(propertyID: property.id, sessionID: session.id).shots.isEmpty
        )
    }

    func testUploadedFastCameraCompletionDoesNotRemainAnOpenDraft() {
        XCTAssertTrue(AppState.uploadedCompletionTriggerFinalizesDraft("fast_lane_complete"))
        XCTAssertTrue(AppState.uploadedCompletionTriggerFinalizesDraft("completeCurrentSessionWithoutZIP"))
        XCTAssertFalse(AppState.uploadedCompletionTriggerFinalizesDraft("draft"))
    }

    func testElevationChecklistCountsSavedTypesAndDistinctAnglesPerElevation() {
        func capture(_ building: String, _ elevation: String, _ detail: String, _ angle: Int) -> ElevationChecklistCapture {
            ElevationChecklistCapture(
                shotID: UUID(), building: building, elevation: elevation,
                detailType: detail, angleIndex: angle
            )
        }
        let captures = [
            capture("B1", "North", "Overview", 1),
            capture("B1", "North", "Overview", 1), // retake is a second photo, not a new angle
            capture("B1", "North", "Elevation", 1),
            capture("B1", "North", "Elevation", 2),
            capture("B1", "North", "Custom Flashing", 1),
            capture("B1", "North", "Custom Flashing", 2),
            capture("B1", "West", "Elevation", 1),
            capture("B2", "North", "Elevation", 3)
        ]
        let north = ElevationChecklist.rows(captures: captures, building: "B1", elevation: "North")
        XCTAssertEqual(north.map(\.title), ["Overview", "Elevation", "Custom Flashing"])
        XCTAssertEqual(north[0].photoCount, 2)
        XCTAssertEqual(north[0].angleCount, 1)
        XCTAssertEqual(north[1].countLabel, "2/3")
        XCTAssertEqual(north[2].photoCount, 2)
        XCTAssertEqual(north[2].angleCount, 2)
        XCTAssertEqual(north[2].countLabel, "2")
        XCTAssertNil(north[2].note)
        let west = ElevationChecklist.rows(captures: captures, building: "B1", elevation: "West Elevation")
        XCTAssertEqual(west.map(\.title), ["Overview", "Elevation"])
        XCTAssertEqual(west[1].countLabel, "1/3")
        XCTAssertEqual(ElevationChecklist.rows(captures: captures, building: "B2", elevation: "North")[1].countLabel, "1/3")
    }

    func testFastLaneCaptureCheckpointsDraftAndSessionJSONAtShutter() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("FastLaneCheckpoint-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = LocalStore(testStorageRootURL: root)
        let org = try store.createOrganization(Organization(name: "Test Organization"))
        let property = try store.createProperty(Property(orgId: org.id, name: "Test Property", address: "100 Test Way"))
        let suiteName = "FastLaneCheckpoint-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(false, forKey: "supabase_enabled")
        defaults.set(false, forKey: "supabase_read_enabled")
        defaults.set(false, forKey: "shadow_write_enabled")
        let metadataWriter = RecordingCapturedShotMetadataWriter(store: store)
        let appState = AppState(
            localStore: store, userDefaults: defaults,
            capturedShotMetadataWriter: metadataWriter
        )
        appState._debugRefreshPropertiesLocallyForTests()
        let deviceID = try XCTUnwrap(defaults.string(forKey: "scoutcapture.deviceIdentifier.v1"))
        let context = ActiveCaptureContext(
            sessionID: UUID(), propertyID: property.id, orgID: org.id,
            sessionType: .fullDocumentation, ownerUserID: nil, ownerEmail: nil,
            ownerDeviceID: deviceID, createdAt: Date().addingTimeInterval(-3600), status: .draft, statusReason: "test"
        )
        let image = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { renderer in
            UIColor.blue.setFill()
            renderer.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        }
        let jpeg = try XCTUnwrap(image.jpegData(compressionQuality: 0.8))
        let captureMetadata = AppState.FastRuntimeCaptureMetadataContext(
            locationMode: "Exterior", building: "B1", elevation: "North",
            detailType: "Overview", angleIndex: 1, isGuided: true
        )
        let result = await appState.saveFastRuntimePrototypeCapture(
            data: jpeg, context: context, capturedAt: Date(), metadataContext: captureMetadata
        )
        XCTAssertTrue(result.success, result.errorMessage ?? "")
        let shot = try XCTUnwrap(result.shot)
        XCTAssertEqual(appState.fastRuntimeDraftsByPropertyID[property.id]?.photoCount, 1)
        let draftRecords = try Data(contentsOf: XCTUnwrap(result.storageRoot)
            .appendingPathComponent("Metadata/fast-lane-shots.json"))
        XCTAssertFalse(draftRecords.isEmpty)
        appState.projectFastRuntimeCaptureToLocalCameraState(context: context, shot: shot)
        XCTAssertEqual(metadataWriter.upsertedShotIDs, [shot.id])
        XCTAssertEqual(metadataWriter.syncedGuidedShotCounts, [1])
        // The draft folder moved after capture; preparation must resolve the stable
        // source and finish the durable original before the upload is scheduled.
        await appState.uploadFastRuntimeOriginalIfNeeded(context: context, shot: shot)
        let durableOriginal = store.originalsDirectoryURL(
            propertyID: property.id, sessionID: context.sessionID
        ).appendingPathComponent("\(shot.id.uuidString).jpg")
        XCTAssertTrue(FastRuntimeOriginalMetadata.containsScoutShotID(
            try Data(contentsOf: durableOriginal), shotID: shot.id
        ))
        let indexed = try store.fetchSessions(propertyID: property.id)
        XCTAssertEqual(indexed.map(\.id), [context.sessionID])
        let sessionMetadata = try store.loadSessionMetadata(propertyID: property.id, sessionID: context.sessionID)
        XCTAssertEqual(sessionMetadata.shots.map(\.shotID), [shot.id])
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.sessionFolderURL(
            propertyID: property.id, sessionID: context.sessionID
        ).appendingPathComponent("session.json").path))
        XCTAssertTrue(appState.propertyCardBadgeModel(for: property.id).showDraft)
        // This fixture has no authenticated owner. Upload preparation requires one;
        // the offline checkpoint remains a resumable draft after the shutter.
        XCTAssertEqual(appState.propertyRowDraftCount, 1)
        XCTAssertEqual(appState.fastRuntimeDraftResumeState(for: property.id)?.context?.sessionID,
                       context.sessionID)
        // A recovered session can have an older verified start than its fast
        // draft index. Guided must use the session start for captured status.
        var restoredSession = try XCTUnwrap(indexed.first)
        restoredSession.startedAt = context.createdAt.addingTimeInterval(-120)
        _ = try store.upsertSession(restoredSession)
        let resumedStart = try XCTUnwrap(
            appState.fastRuntimeDraftResumeState(for: property.id)?.context?.createdAt
        )
        XCTAssertEqual(resumedStart.timeIntervalSince1970,
                       restoredSession.startedAt.timeIntervalSince1970, accuracy: 1)
        XCTAssertEqual(appState.preferredPropertyEntrySessionID(for: property.id), context.sessionID)

        // An older indexed draft must not displace a newer interrupted capture.
        let newerSessionID = UUID()
        let newerShotID = UUID()
        try store.ensureSessionFileStorage(propertyID: property.id, sessionID: newerSessionID)
        let newerOriginal = store.originalsDirectoryURL(propertyID: property.id, sessionID: newerSessionID)
            .appendingPathComponent("\(newerShotID.uuidString).jpg")
        try jpeg.write(to: newerOriginal, options: .atomic)
        let newerGuided = GuidedShot(
            title: "B1 North Window", building: "B1", targetElevation: "North",
            detailType: "Window", angleIndex: 1,
            shot: Shot(id: newerShotID, capturedAt: Date().addingTimeInterval(60), imageLocalIdentifier: newerOriginal.path),
            isCompleted: true
        )
        try store.saveGuidedShots([newerGuided], propertyID: property.id)
        let selectedDraft = try XCTUnwrap(appState.fastRuntimeDraftResumeState(for: property.id))
        XCTAssertEqual(selectedDraft.context?.sessionID, newerSessionID)
        XCTAssertEqual(selectedDraft.summary?.photoCount, 1)
    }

    func testFastDraftResumeUsesSavedCaptureTimeWhenIndexStartWasReset() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("FastDraftResetStart-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = LocalStore(testStorageRootURL: root)
        let org = try store.createOrganization(Organization(name: "Test Organization"))
        let property = try store.createProperty(Property(orgId: org.id, name: "Recovered Property"))
        let suiteName = "FastDraftResetStart-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(false, forKey: "supabase_enabled")
        defaults.set(false, forKey: "supabase_read_enabled")
        defaults.set(false, forKey: "shadow_write_enabled")
        let appState = AppState(localStore: store, userDefaults: defaults)
        defer { appState.shutdown() }
        appState._debugRefreshPropertiesLocallyForTests()
        let resetStart = Date()
        let capturedAt = resetStart.addingTimeInterval(-3_600)
        let context = ActiveCaptureContext(
            sessionID: UUID(), propertyID: property.id, orgID: org.id,
            sessionType: .fullDocumentation, ownerUserID: nil, ownerEmail: nil,
            ownerDeviceID: try XCTUnwrap(defaults.string(forKey: "scoutcapture.deviceIdentifier.v1")),
            createdAt: resetStart, status: .draft, statusReason: "recovered_reset_start"
        )
        let image = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { renderer in
            UIColor.blue.setFill()
            renderer.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        }
        let save = await appState.saveFastRuntimePrototypeCapture(
            data: try XCTUnwrap(image.jpegData(compressionQuality: 0.8)),
            context: context,
            capturedAt: capturedAt,
            metadataContext: AppState.FastRuntimeCaptureMetadataContext(
                locationMode: "Exterior", building: "B1", elevation: "North",
                detailType: "Overview", angleIndex: 1, isGuided: true
            )
        )
        XCTAssertTrue(save.success, save.errorMessage ?? "")
        let resumed = try XCTUnwrap(appState.fastRuntimeDraftResumeState(for: property.id))
        let resumedStart = try XCTUnwrap(resumed.context?.createdAt)
        XCTAssertLessThanOrEqual(resumedStart.timeIntervalSince1970,
                                 capturedAt.timeIntervalSince1970)
    }

    func testFlaggedGuidedCaptureKeepsOnePhotoAndCreatesAnActiveIssue() async throws {
        let externalRoot = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
        let root = externalRoot.appendingPathComponent("FlaggedGuidedCapture-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = LocalStore(testStorageRootURL: root)
        let org = try store.createOrganization(Organization(name: "Test Organization"))
        let property = try store.createProperty(Property(orgId: org.id, name: "Test Property", address: "100 Test Way"))
        let suiteName = "FlaggedGuidedCapture-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(false, forKey: "supabase_enabled")
        defaults.set(false, forKey: "supabase_read_enabled")
        defaults.set(false, forKey: "shadow_write_enabled")
        let appState = AppState(localStore: store, userDefaults: defaults)
        appState._debugRefreshPropertiesLocallyForTests()
        let deviceID = try XCTUnwrap(defaults.string(forKey: "scoutcapture.deviceIdentifier.v1"))
        let context = ActiveCaptureContext(
            sessionID: UUID(), propertyID: property.id, orgID: org.id,
            sessionType: .fullDocumentation, ownerUserID: nil, ownerEmail: nil,
            ownerDeviceID: deviceID, createdAt: Date(), status: .draft, statusReason: "test"
        )
        let guidedID = UUID()
        let issueID = UUID()
        try store.saveGuidedShots([
            GuidedShot(id: guidedID, title: "B1 North Downspout", building: "B1",
                       targetElevation: "North", detailType: "Downspout", angleIndex: 1)
        ], propertyID: property.id)
        let image = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { renderer in
            UIColor.blue.setFill()
            renderer.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        }
        let jpeg = try XCTUnwrap(image.jpegData(compressionQuality: 0.8))
        let save = await appState.saveFastRuntimePrototypeCapture(
            data: jpeg, context: context, capturedAt: Date(),
            metadataContext: AppState.FastRuntimeCaptureMetadataContext(
                locationMode: "Exterior", building: "B1", elevation: "North",
                detailType: "Downspout", detailNote: "Loose downspout",
                priority: "High", angleIndex: 1, isGuided: true, isFlagged: true,
                issueID: issueID, issueStatus: "active", captureIntentSource: "guided"
            )
        )
        XCTAssertTrue(save.success, save.errorMessage ?? "")
        let shot = try XCTUnwrap(save.shot)
        let storageRoot = try XCTUnwrap(save.storageRoot)
        appState.projectFastRuntimeCaptureToLocalCameraState(context: context, shot: shot, guidedID: guidedID)

        let recordsData = try Data(contentsOf: storageRoot.appendingPathComponent("Metadata/fast-lane-shots.json"))
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let records = try decoder.decode([AppState.FastRuntimePrototypeShotRecord].self, from: recordsData)
        XCTAssertEqual(records.map(\.id), [shot.id])
        XCTAssertEqual(records.first?.metadataContext?.isGuided, true)
        XCTAssertEqual(records.first?.metadataContext?.isFlagged, true)
        XCTAssertEqual(records.first?.metadataContext?.issueID, issueID)

        let session = try store.loadSessionMetadata(propertyID: property.id, sessionID: context.sessionID)
        XCTAssertEqual(session.shots.map(\.shotID), [shot.id])
        XCTAssertEqual(session.shots.first?.issueID, issueID)
        XCTAssertEqual(session.shots.first?.noteText, "Loose downspout")
        let issues = try store.fetchObservations(propertyID: property.id)
        XCTAssertEqual(issues.count, 1)
        XCTAssertEqual(issues.first?.id, issueID)
        XCTAssertEqual(issues.first?.status, .active)
        XCTAssertEqual(issues.first?.linkedShotID, shot.id)
        XCTAssertEqual(issues.first?.shots.map(\.id), [shot.id])
        let guided = try store.fetchGuidedShots(propertyID: property.id)
        XCTAssertEqual(guided.count, 1)
        XCTAssertTrue(guided[0].isRetired)

        let manuallyRetired = GuidedShot(
            status: .retired, title: "B1 West Window", building: "B1",
            targetElevation: "West", detailType: "Window", angleIndex: 1,
            isRetired: true, retiredAt: Date(), retiredInSessionID: context.sessionID
        )
        try store.saveGuidedShots(guided + [manuallyRetired], propertyID: property.id)
        let sideControls = appState.fastRuntimePreviewSideControlPayload(
            propertyID: property.id,
            sessionType: context.sessionType,
            currentSessionID: context.sessionID
        )
        XCTAssertEqual(sideControls.activeObservations.map(\.id), [issueID])
        XCTAssertEqual(sideControls.retiredGuidedShots.map(\.id), [manuallyRetired.id])
    }

    func testReclassifyingCapturedGuidedShotKeepsOnePhotoAndCompletedChecklistRow() async throws {
        let externalRoot = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
        let root = externalRoot.appendingPathComponent("GuidedReclassification-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = LocalStore(testStorageRootURL: root)
        let org = try store.createOrganization(Organization(name: "Test Organization"))
        let property = try store.createProperty(Property(orgId: org.id, name: "Test Property", address: "100 Test Way"))
        let suiteName = "GuidedReclassification-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(false, forKey: "supabase_enabled")
        defaults.set(false, forKey: "supabase_read_enabled")
        defaults.set(false, forKey: "shadow_write_enabled")
        let appState = AppState(localStore: store, userDefaults: defaults)
        appState._debugRefreshPropertiesLocallyForTests()
        let deviceID = try XCTUnwrap(defaults.string(forKey: "scoutcapture.deviceIdentifier.v1"))
        let context = ActiveCaptureContext(
            sessionID: UUID(), propertyID: property.id, orgID: org.id,
            sessionType: .fullDocumentation, ownerUserID: nil, ownerEmail: nil,
            ownerDeviceID: deviceID, createdAt: Date(), status: .draft, statusReason: "test"
        )
        let guidedID = UUID()
        try store.saveGuidedShots([
            GuidedShot(id: guidedID, title: "B1 East Overview", building: "B1",
                       targetElevation: "East", detailType: "Overview", angleIndex: 8)
        ], propertyID: property.id)
        let image = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { renderer in
            UIColor.blue.setFill()
            renderer.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        }
        let jpeg = try XCTUnwrap(image.jpegData(compressionQuality: 0.8))
        let save = await appState.saveFastRuntimePrototypeCapture(
            data: jpeg, context: context, capturedAt: Date(),
            metadataContext: AppState.FastRuntimeCaptureMetadataContext(
                locationMode: "Exterior", building: "B1", elevation: "East",
                detailType: "Overview", angleIndex: 8, isGuided: true
            )
        )
        XCTAssertTrue(save.success, save.errorMessage ?? "")
        let shot = try XCTUnwrap(save.shot)
        let storageRoot = try XCTUnwrap(save.storageRoot)
        appState.projectFastRuntimeCaptureToLocalCameraState(context: context, shot: shot, guidedID: guidedID)
        XCTAssertTrue(appState.fastRuntimeReclassifyGuidedShot(
            propertyID: property.id, sessionID: context.sessionID, guidedShotID: guidedID,
            building: "B1", elevation: "East", detailType: "Roofline",
            storageRoot: storageRoot
        ))
        let recordsData = try Data(contentsOf: storageRoot.appendingPathComponent("Metadata/fast-lane-shots.json"))
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let records = try decoder.decode([AppState.FastRuntimePrototypeShotRecord].self, from: recordsData)
        XCTAssertEqual(records.count, 1)
        XCTAssertEqual(records[0].id, shot.id)
        XCTAssertEqual(records[0].metadataContext?.detailType, "Roofline")
        XCTAssertEqual(records[0].metadataContext?.angleIndex, 1)
        XCTAssertEqual(records[0].metadataContext?.shotKey,
                       ShotMetadata.makeShotKey(building: "B1", elevation: "East", detailType: "Roofline", angleIndex: 1))
        let rows = try store.fetchGuidedShots(propertyID: property.id)
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows[0].shot?.id, shot.id)
        XCTAssertTrue(rows[0].isCompleted)
        XCTAssertEqual(rows[0].detailType, "Roofline")
        XCTAssertEqual(rows[0].angleIndex, 1)
        let session = try store.loadSessionMetadata(propertyID: property.id, sessionID: context.sessionID)
        XCTAssertEqual(session.shots.count, 1)
        XCTAssertEqual(session.shots[0].shotID, shot.id)
        XCTAssertEqual(session.shots[0].detailType, "Roofline")
        XCTAssertEqual(session.shots[0].angleIndex, 1)
        XCTAssertEqual(session.guidedShots.count, 1)
        XCTAssertEqual(session.guidedShots[0].shot?.id, shot.id)
    }

    func testReclassifyingCapturedFlaggedIssueKeepsOnePhotoAndItsIssueLink() async throws {
        let externalRoot = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
        let root = externalRoot.appendingPathComponent("FlaggedReclassification-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = LocalStore(testStorageRootURL: root)
        let org = try store.createOrganization(Organization(name: "Test Organization"))
        let property = try store.createProperty(Property(orgId: org.id, name: "Test Property", address: "100 Test Way"))
        let suiteName = "FlaggedReclassification-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(false, forKey: "supabase_enabled")
        defaults.set(false, forKey: "supabase_read_enabled")
        defaults.set(false, forKey: "shadow_write_enabled")
        let appState = AppState(localStore: store, userDefaults: defaults)
        appState._debugRefreshPropertiesLocallyForTests()
        let deviceID = try XCTUnwrap(defaults.string(forKey: "scoutcapture.deviceIdentifier.v1"))
        let context = ActiveCaptureContext(
            sessionID: UUID(), propertyID: property.id, orgID: org.id,
            sessionType: .fullDocumentation, ownerUserID: nil, ownerEmail: nil,
            ownerDeviceID: deviceID, createdAt: Date(), status: .draft, statusReason: "test"
        )
        let issueID = UUID()
        let image = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { renderer in
            UIColor.blue.setFill()
            renderer.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        }
        let jpeg = try XCTUnwrap(image.jpegData(compressionQuality: 0.8))
        let save = await appState.saveFastRuntimePrototypeCapture(
            data: jpeg, context: context, capturedAt: Date(),
            metadataContext: AppState.FastRuntimeCaptureMetadataContext(
                locationMode: "Exterior", building: "B1", elevation: "East",
                detailType: "Overview", angleIndex: 8, isFlagged: true,
                issueID: issueID, issueStatus: "active"
            )
        )
        XCTAssertTrue(save.success, save.errorMessage ?? "")
        let shot = try XCTUnwrap(save.shot)
        let storageRoot = try XCTUnwrap(save.storageRoot)
        appState.projectFastRuntimeCaptureToLocalCameraState(context: context, shot: shot)
        try store.saveGuidedShots([
            GuidedShot(title: "B1 East Roofline", building: "B1",
                       targetElevation: "East", detailType: "Roofline", angleIndex: 1)
        ], propertyID: property.id)
        XCTAssertTrue(appState.fastRuntimeReclassifyObservation(
            propertyID: property.id, sessionID: context.sessionID, observationID: issueID,
            building: "B1", elevation: "East", detailType: "Roofline", storageRoot: storageRoot
        ))

        let recordsData = try Data(contentsOf: storageRoot.appendingPathComponent("Metadata/fast-lane-shots.json"))
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let records = try decoder.decode([AppState.FastRuntimePrototypeShotRecord].self, from: recordsData)
        XCTAssertEqual(records.count, 1)
        XCTAssertEqual(records[0].id, shot.id)
        XCTAssertEqual(records[0].metadataContext?.issueID, issueID)
        XCTAssertEqual(records[0].metadataContext?.detailType, "Roofline")
        XCTAssertEqual(records[0].metadataContext?.angleIndex, 2)
        XCTAssertEqual(records[0].metadataContext?.shotKey,
                       ShotMetadata.makeShotKey(building: "B1", elevation: "East", detailType: "Roofline", angleIndex: 2))
        let observations = try store.fetchObservations(propertyID: property.id)
        XCTAssertEqual(observations.count, 1)
        XCTAssertEqual(observations[0].id, issueID)
        XCTAssertEqual(observations[0].linkedShotID, shot.id)
        XCTAssertEqual(observations[0].shots.map(\.id), [shot.id])
        XCTAssertEqual(observations[0].detailType, "Roofline")
        XCTAssertEqual(observations[0].guidedShots.first?.detailType, "Roofline")
        XCTAssertEqual(observations[0].guidedShots.first?.angleIndex, 2)
        var legacyIssueWithoutTargetAngle = observations[0]
        legacyIssueWithoutTargetAngle.targetAngleIndex = nil
        XCTAssertEqual(appState.fastRuntimeNextReclassifiedAngles(
            propertyID: property.id, sessionID: context.sessionID,
            observations: [legacyIssueWithoutTargetAngle]
        )[issueID], 2)
        XCTAssertTrue(observations[0].historyEvents.contains { $0.kind == .reclassified && $0.shotID == shot.id })
        let session = try store.loadSessionMetadata(propertyID: property.id, sessionID: context.sessionID)
        XCTAssertEqual(session.shots.count, 1)
        XCTAssertEqual(session.shots[0].shotID, shot.id)
        XCTAssertEqual(session.shots[0].issueID, issueID)
        XCTAssertEqual(session.shots[0].detailType, "Roofline")
        XCTAssertEqual(session.shots[0].angleIndex, 2)
        let originals = try FileManager.default.contentsOfDirectory(
            at: store.originalsFolderURL(propertyID: property.id, sessionID: context.sessionID),
            includingPropertiesForKeys: nil
        )
        XCTAssertEqual(originals.count, 1)
        // Drain the queued annotation and verify the projected original changed
        // classification without a second JPEG being written.
        try await FastRuntimeOriginalMetadata.prepareForUpload([])
        let finished = try Data(contentsOf: originals[0])
        let source = try XCTUnwrap(CGImageSourceCreateWithData(finished as CFData, nil))
        let properties = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        let exif = try XCTUnwrap(properties[kCGImagePropertyExifDictionary] as? [CFString: Any])
        let comment = try XCTUnwrap(exif[kCGImagePropertyExifUserComment] as? String)
        XCTAssertTrue(comment.contains("shotID=\(shot.id.uuidString)"))
        XCTAssertTrue(comment.contains("detailType=Roofline"))
        XCTAssertTrue(comment.contains("angleIndex=2"))
        XCTAssertTrue(comment.contains("shotKey=\(try XCTUnwrap(records[0].metadataContext).shotKey)"))
    }

    func testReclassifyingPriorSessionActiveIssueStoresTargetAngleWithoutRelabelingOriginal() async throws {
        let externalRoot = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
        let root = externalRoot.appendingPathComponent("HistoricalIssueReclassification-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = LocalStore(testStorageRootURL: root)
        let org = try store.createOrganization(Organization(name: "Test Organization"))
        let property = try store.createProperty(Property(orgId: org.id, name: "Test Property", address: "100 Test Way"))
        let suiteName = "HistoricalIssueReclassification-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(false, forKey: "supabase_enabled")
        defaults.set(false, forKey: "supabase_read_enabled")
        defaults.set(false, forKey: "shadow_write_enabled")
        let appState = AppState(localStore: store, userDefaults: defaults)
        appState._debugRefreshPropertiesLocallyForTests()
        let deviceID = try XCTUnwrap(defaults.string(forKey: "scoutcapture.deviceIdentifier.v1"))
        let previousSessionID = UUID()
        let context = ActiveCaptureContext(
            sessionID: previousSessionID, propertyID: property.id, orgID: org.id,
            sessionType: .fullDocumentation, ownerUserID: nil, ownerEmail: nil,
            ownerDeviceID: deviceID, createdAt: Date(), status: .draft, statusReason: "test"
        )
        let issueID = UUID()
        let image = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { renderer in
            UIColor.blue.setFill()
            renderer.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        }
        let jpeg = try XCTUnwrap(image.jpegData(compressionQuality: 0.8))
        let save = await appState.saveFastRuntimePrototypeCapture(
            data: jpeg, context: context, capturedAt: Date(),
            metadataContext: AppState.FastRuntimeCaptureMetadataContext(
                locationMode: "Exterior", building: "B1", elevation: "North",
                detailType: "Overview", angleIndex: 8, isFlagged: true,
                issueID: issueID, issueStatus: "active"
            )
        )
        XCTAssertTrue(save.success, save.errorMessage ?? "")
        let shot = try XCTUnwrap(save.shot)
        appState.projectFastRuntimeCaptureToLocalCameraState(context: context, shot: shot)

        let currentSessionID = UUID()
        XCTAssertTrue(appState.fastRuntimeReclassifyObservation(
            propertyID: property.id, sessionID: currentSessionID, observationID: issueID,
            building: "B1", elevation: "North", detailType: "Window"
        ))

        let observation = try XCTUnwrap(store.fetchObservations(propertyID: property.id).first)
        XCTAssertEqual(observation.detailType, "Window")
        XCTAssertEqual(observation.targetAngleIndex, 1)
        XCTAssertEqual(observation.guidedShots.first?.detailType, "Overview")
        XCTAssertEqual(observation.guidedShots.first?.angleIndex, 8)
        var legacyIssueWithoutTargetAngle = observation
        legacyIssueWithoutTargetAngle.targetAngleIndex = nil
        XCTAssertEqual(appState.fastRuntimeNextReclassifiedAngles(
            propertyID: property.id, sessionID: currentSessionID,
            observations: [legacyIssueWithoutTargetAngle]
        )[issueID], 1)
        let original = try store.loadSessionMetadata(propertyID: property.id, sessionID: previousSessionID)
        XCTAssertEqual(original.shots.first?.detailType, "Overview")
        XCTAssertEqual(original.shots.first?.angleIndex, 8)
    }

    func testMissingSessionJSONRecoversOnlyOriginalsInCurrentContainerAndIsIdempotent() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("GuidedSessionDurability-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = LocalStore(testStorageRootURL: root)
        let org = try store.createOrganization(Organization(name: "Test Organization"))
        let property = try store.createProperty(Property(orgId: org.id, name: "Test Property", address: "100 Test Way"))
        let suiteName = "GuidedSessionDurability-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(false, forKey: "supabase_enabled")
        defaults.set(false, forKey: "supabase_read_enabled")
        defaults.set(false, forKey: "shadow_write_enabled")
        // Populate AppState's session cache before the interrupted capture is
        // left on disk. Property entry must refresh this stale cache.
        let appState = AppState(localStore: store, userDefaults: defaults)
        appState._debugRefreshPropertiesLocallyForTests()
        appState.selectProperty(id: property.id)
        let liveSessionID = UUID()
        let staleSessionID = UUID()
        let captureDate = Date().addingTimeInterval(-60)
        try store.ensureSessionFileStorage(propertyID: property.id, sessionID: liveSessionID)

        let guidedShots: [GuidedShot] = try (0..<8).map { index in
            let shotID = UUID()
            let sessionID = index < 3 ? liveSessionID : staleSessionID
            let originalURL = store.originalsDirectoryURL(propertyID: property.id, sessionID: sessionID)
                .appendingPathComponent("\(shotID.uuidString).jpg")
            if index < 3 {
                try Data([0xFF, 0xD8, 0xFF, 0xD9]).write(to: originalURL, options: .atomic)
            }
            return GuidedShot(
                title: "Checkpoint \(index)",
                building: "B1",
                targetElevation: "North",
                detailType: "Detail \(index)",
                angleIndex: 1,
                shot: Shot(id: shotID, capturedAt: captureDate.addingTimeInterval(Double(index)), imageLocalIdentifier: originalURL.path),
                isCompleted: true
            )
        }
        try store.saveGuidedShots(guidedShots, propertyID: property.id)

        XCTAssertEqual(appState.preferredPropertyEntrySessionID(for: property.id), liveSessionID)
        let recovered = try store.fetchSessionsForCacheBuild(propertyID: property.id)
        XCTAssertEqual(recovered.map(\.id), [liveSessionID])
        let metadata = try store.loadSessionMetadata(propertyID: property.id, sessionID: liveSessionID)
        XCTAssertEqual(Set(metadata.shots.map(\.shotID)), Set(guidedShots.prefix(3).compactMap { $0.shot?.id }))
        XCTAssertEqual(metadata.shots.count, 3)
        XCTAssertEqual(metadata.guidedShots.filter(\.isCompleted).count, 3)
        XCTAssertEqual(metadata.guidedShots.filter { !$0.isCompleted }.count, 5)
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.sessionFolderURL(propertyID: property.id, sessionID: liveSessionID).appendingPathComponent("session.json").path))

        let repeated = try store.fetchSessions(propertyID: property.id)
        XCTAssertEqual(repeated.count, 1)
        XCTAssertEqual(try store.loadSessionMetadata(propertyID: property.id, sessionID: liveSessionID).shots.count, 3)

        // Existing photos can survive with their guided links and checklist
        // snapshot missing. Reopening the property must repair those links.
        var unlinked = try store.loadSessionMetadata(propertyID: property.id, sessionID: liveSessionID)
        for index in unlinked.shots.indices { unlinked.shots[index].isGuided = false }
        unlinked.guidedShots = []
        unlinked.orgID = UUID() // The demo property moved to a different organization.
        try store.saveSessionMetadataAtomically(
            propertyID: property.id, sessionID: liveSessionID, metadata: unlinked
        )
        _ = try store.fetchSessions(propertyID: property.id)
        let relinked = try store.loadSessionMetadata(propertyID: property.id, sessionID: liveSessionID)
        XCTAssertEqual(relinked.shots.filter(\.isGuided).count, 3)
        XCTAssertEqual(relinked.guidedShots.filter(\.isCompleted).count, 3)
        XCTAssertEqual(relinked.guidedShots.filter { !$0.isCompleted }.count, 5)

        let fastDraft = try XCTUnwrap(appState.fastRuntimeDraftResumeState(for: property.id))
        XCTAssertEqual(fastDraft.context?.sessionID, liveSessionID)
        XCTAssertEqual(fastDraft.summary?.photoCount, 3)
        let fastRecordsURL = try XCTUnwrap(fastDraft.storageRoot)
            .appendingPathComponent("Metadata/fast-lane-shots.json")
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let fastRecords = try decoder.decode(
            [AppState.FastRuntimePrototypeShotRecord].self,
            from: Data(contentsOf: fastRecordsURL)
        )
        XCTAssertEqual(Set(fastRecords.map(\.id)), Set(guidedShots.prefix(3).compactMap { $0.shot?.id }))
        XCTAssertTrue(fastRecords.allSatisfy { FileManager.default.fileExists(atPath: $0.localFilePath) })
        XCTAssertEqual(appState.fastRuntimeDraftResumeState(for: property.id)?.summary?.photoCount, 3)

        XCTAssertEqual(appState.startSession(skipPropertyStatusPreflight: true)?.id, liveSessionID)
    }
}
