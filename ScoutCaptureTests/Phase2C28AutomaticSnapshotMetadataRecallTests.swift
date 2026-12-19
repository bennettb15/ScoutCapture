import XCTest
import CryptoKit
import Storage
@testable import ScoutCapture

@MainActor
private final class DraftStartSessionReader: SessionReadRepository {
    let startedAt: Date

    init(startedAt: Date) { self.startedAt = startedAt }

    func ids(organizationID: UUID, propertyID: UUID, sessionID: UUID?) async throws -> [UUID] { [] }
    func activityLookup(ids: [UUID]) async throws -> [SessionActivityLookupRecord] { [] }
    func delta(organizationID: UUID, updatedAfter: Date?) async throws -> [RemoteSessionDeltaRecord] { [] }
    func updatedAt(sessionID: UUID, propertyID: UUID, organizationID: UUID) async throws -> Date? { nil }
    func divergence(organizationID: UUID) async throws -> [DivergenceRemoteSessionRecord] { [] }
    func remoteOnlyDetails(organizationID: UUID) async throws -> [RemoteOnlySessionDetailSessionRecord] { [] }
    func canonical(organizationID: UUID, propertyID: UUID, sessionID: UUID?) async throws -> [CanonicalReadRemoteSessionRecord] { [] }
    func canonical(ids: [UUID]) async throws -> [CanonicalReadRemoteSessionRecord] { [] }
    func activeParent(sessionID: UUID) async throws -> SessionSnapshotRemoteSessionPreflightRow? { nil }
    func lifecycle(sessionID: UUID, propertyID: UUID, organizationID: UUID) async throws -> RemoteSessionLifecycleReplayRecord? { nil }
    func coordination(sessionID: UUID, propertyID: UUID, organizationID: UUID) async throws -> RemoteSessionCoordinationRecord? { nil }
    func deletePreflight(sessionID: UUID, propertyID: UUID, organizationID: UUID) async throws -> RemoteSessionDeletePreflightRecord? { nil }
    func activePropertySessions(propertyID: UUID, organizationID: UUID) async throws -> [RemotePropertySessionLockRecord] { [] }
    func identities(organizationID: UUID) async throws -> [SessionIdentityRecord] { [] }
    func identity(sessionID: UUID, propertyID: UUID, organizationID: UUID) async throws -> SessionIdentityRecord? {
        let date = ISO8601DateFormatter().string(from: startedAt)
        return SessionIdentityRecord(id: sessionID, orgID: organizationID, propertyID: propertyID,
                                     title: nil, status: "draft", startedAt: date)
    }
    func reportSession(sessionID: UUID, propertyID: UUID) async throws -> FastRuntimeReportRemoteSessionRecord? { nil }
    func finalizedCandidates(propertyID: UUID, organizationID: UUID) async throws -> [RemoteSessionDeltaRecord] { [] }
    func captureProfile(sessionID: UUID, propertyID: UUID, organizationID: UUID) async throws -> SessionCaptureProfileWriteResult? { nil }
    func recentlyDeleted(organizationID: UUID, propertyID: UUID?) async throws -> [SessionRecentlyDeletedRecord] { [] }
}

@MainActor
final class Phase2C28AutomaticSnapshotMetadataRecallTests: XCTestCase {
    func testCompletedGuidedHistoryKeepsLatestServerPhotoPerAngleAndExcludesDrafts() throws {
        let baseline = UUID()
        let followUp = UUID()
        let draft = UUID()
        let firstAngle = UUID()
        let secondAngle = UUID()
        let replacement = UUID()
        let retired = UUID()
        let uncompleted = UUID()
        let data = Data("""
            [
              {"id":"\(firstAngle)","session_id":"\(baseline)","created_at":"2026-12-01T10:00:00Z",
               "building":"B1","elevation":"North","detail_type":"Overview","angle_index":1,
               "is_guided":true,"is_flagged":false},
              {"id":"\(secondAngle)","session_id":"\(followUp)","created_at":"2026-12-02T10:00:00Z",
               "building":"B1","elevation":"North","detail_type":"Overview","angle_index":2,
               "is_guided":true,"is_flagged":false},
              {"id":"\(replacement)","session_id":"\(followUp)","created_at":"2026-12-02T11:00:00Z",
               "building":"B1","elevation":"North","detail_type":"Overview","angle_index":1,
               "is_guided":true,"is_flagged":false,"supersedes_shot_id":"\(firstAngle)"},
              {"id":"\(retired)","session_id":"\(followUp)","created_at":"2026-12-02T12:00:00Z",
               "building":"B1","elevation":"South","detail_type":"Overview","angle_index":1,
               "is_guided":true,"is_flagged":false,"lifecycle_state":"retired","hidden_from_gallery":true},
              {"id":"\(uncompleted)","session_id":"\(draft)","created_at":"2026-12-03T10:00:00Z",
               "building":"B1","elevation":"North","detail_type":"Overview","angle_index":3,
               "is_guided":true,"is_flagged":false}
            ]
            """.utf8)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let rows = try decoder.decode([RemoteShotMetadataRecord].self, from: data)
        XCTAssertEqual(
            AppState.completedGuidedRemoteShotIDs(rows, completedSessionIDs: [baseline, followUp]),
            Set([replacement, secondAngle, retired])
        )
        XCTAssertEqual(
            AppState.completedGuidedRemoteShotIDs(
                rows, completedSessionIDs: [baseline, followUp], includeRetired: false
            ),
            Set([replacement, secondAngle])
        )
    }

    func testFlaggedPromotionConsumesOnlyItsGuidedAngleAcrossVisits() throws {
        let baseline = UUID(), promoted = UUID(), later = UUID()
        let first = UUID(), second = UUID(), replacement = UUID()
        func history(guided: Bool = true, status: String = "active", deleted: Bool = false,
                     link: Bool = true, fresh: Bool = false) throws -> [RemoteShotMetadataRecord] {
            let rows = """
            [
              {"id":"\(first)","session_id":"\(baseline)","created_at":"2026-12-01T10:00:00Z",
               "shot_key":"b1|north|pool|1","is_guided":true,"is_flagged":false},
              {"id":"\(second)","session_id":"\(baseline)","created_at":"2026-12-01T10:01:00Z",
               "shot_key":"b1|north|pool|2","is_guided":true,"is_flagged":false},
              {"id":"\(UUID())","session_id":"\(promoted)","created_at":"2026-12-02T10:00:00Z",
               "shot_key":"b1|north|pool|2","logical_shot_identity":"visit|flagged|issue|b1|north|pool|1",
               "is_guided":\(guided),"is_flagged":true,"issue_id":"\(UUID())","issue_status":"\(status)",
               "supersedes_shot_id":\(link ? "\"\(first)\"" : "null"),
               "deleted_at":\(deleted ? "\"2026-12-03T10:00:00Z\"" : "null")},
              {"id":"\(replacement)","session_id":"\(later)","created_at":"2026-12-04T10:00:00Z",
               "shot_key":"b1|north|pool|1","is_guided":true,"is_flagged":false}
            ]
            """
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let result = try decoder.decode([RemoteShotMetadataRecord].self, from: Data(rows.utf8))
            return fresh ? result : Array(result.dropLast())
        }
        func selected(_ rows: [RemoteShotMetadataRecord], _ completed: Set<UUID>) -> Set<UUID>? {
            AppState.completedGuidedRemoteShotIDs(rows.reversed(), completedSessionIDs: completed)
        }
        for status in ["active", "pending_review", "resolved"] {
            XCTAssertEqual(selected(try history(status: status), [baseline, promoted]), [second])
        }
        XCTAssertEqual(selected(try history(link: false), [baseline, promoted]), [second])
        XCTAssertEqual(selected(try history(guided: false), [baseline, promoted]), [first, second])
        XCTAssertEqual(selected(try history(deleted: true), [baseline, promoted]), [first, second])
        XCTAssertEqual(selected(try history(), [baseline]), [first, second])
        XCTAssertEqual(selected(try history(fresh: true), [baseline, promoted, later]), [replacement, second])
    }

    func testCompletedPromotionDoesNotReappearInGuidedOrRestoreOnAnotherPhone() async throws {
        let fixture = try makeFixture()
        let property = fixture.property.id, org = fixture.orgID
        let baseline = UUID(), promoted = UUID(), original = UUID(), manual = UUID()
        let rows = """
        [
          {"id":"\(original)","property_id":"\(property)","org_id":"\(org)","session_id":"\(baseline)",
           "building":"B1","elevation":"North","detail_type":"Pool","angle_index":1,"is_guided":true,
           "created_at":"2026-12-01T10:00:00Z","logical_shot_identity":"visit|normal|b1|north|overview|1"},
          {"id":"\(manual)","property_id":"\(property)","org_id":"\(org)","session_id":"\(baseline)",
           "building":"B1","elevation":"North","detail_type":"Pool","angle_index":2,"is_guided":true,
           "created_at":"2026-12-01T10:01:00Z","lifecycle_state":"retired","hidden_from_gallery":true},
          {"id":"\(UUID())","property_id":"\(property)","org_id":"\(org)","session_id":"\(promoted)",
           "building":"B1","elevation":"North","detail_type":"Pool","angle_index":1,"is_guided":true,
           "is_flagged":true,"issue_id":"\(UUID())","issue_status":"active","supersedes_shot_id":"\(original)",
           "created_at":"2026-12-02T10:00:00Z"}
        ]
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let history = try decoder.decode([RemoteShotMetadataRecord].self, from: Data(rows.utf8))
        for status in [GuidedCheckpointStatus.active, .retired, nil] {
            let seed = status.map {
                GuidedShot(id: original, status: $0, title: "B1 North Pool", building: "B1",
                           targetElevation: "North", detailType: "Pool", angleIndex: 1,
                           shot: Shot(id: original), isCompleted: true, isRetired: $0 == .retired)
            }
            try fixture.deviceBStore.saveGuidedShots(seed.map { [$0] } ?? [], propertyID: property)
            for _ in 0..<2 {
                _ = await fixture.appState.mergeRemoteOrdinaryGuidedReferences(
                    history, propertyID: property, activeOrganizationID: org,
                    completedServerSessionIDs: [baseline, promoted])
                let saved = try fixture.deviceBStore.fetchGuidedShotsForFastCapture(propertyID: property)
                XCTAssertEqual(saved.map(\.id), [manual])
                XCTAssertTrue(saved.first?.isRetired == true)
            }
        }
    }

    func testRetakePredecessorUsesPersistedGuidedPhotoAcrossScopedCameraView() throws {
        let fixture = try makeFixture()
        let previousShotID = UUID()
        let checkpointID = UUID()
        try fixture.deviceBStore.saveGuidedShots([
            GuidedShot(
                id: checkpointID,
                title: "B1 North Landscaping",
                building: "B1",
                targetElevation: "North",
                detailType: "Landscaping",
                angleIndex: 1,
                shot: Shot(id: previousShotID),
                isCompleted: true
            )
        ], propertyID: fixture.property.id)

        // The camera intentionally scopes a prior photo out of its current
        // session row, but its persisted checkpoint retains the source ID.
        XCTAssertEqual(
            fixture.appState.fastRuntimeGuidedPredecessorShotID(
                propertyID: fixture.property.id,
                guidedID: checkpointID
            ),
            previousShotID
        )
    }

    func testVerifiedFollowUpModeWinsOverStaleMetadataDefault() throws {
        let fixture = try makeFixture()
        var session = fixture.session
        session.fullDocumentationMode = .followUp
        _ = try fixture.deviceBStore.upsertSession(session)
        XCTAssertEqual(
            try fixture.deviceBStore.fetchSessions(propertyID: fixture.property.id)
                .first(where: { $0.id == session.id })?.fullDocumentationMode,
            .followUp
        )

        var metadata = try fixture.deviceBStore.loadSessionMetadata(
            propertyID: fixture.property.id,
            sessionID: session.id
        )
        metadata.fullDocumentationMode = .completeCapture
        try fixture.deviceBStore.saveSessionMetadataAtomically(
            propertyID: fixture.property.id,
            sessionID: session.id,
            metadata: metadata
        )

        XCTAssertEqual(
            try fixture.deviceBStore.loadSessionMetadata(
                propertyID: fixture.property.id,
                sessionID: session.id
            ).fullDocumentationMode,
            .followUp
        )
    }

    func testSnapshotModeDecodeAcceptsAndroidPartialGuidedPhoto() throws {
        let sessionID = UUID()
        let propertyID = UUID()
        let orgID = UUID()
        let raw = Data("""
        {
          "orgID":"\(orgID)", "propertyID":"\(propertyID)", "sessionID":"\(sessionID)",
          "sessionType":"full_documentation", "fullDocumentationMode":"follow_up",
          "startedAt":"2026-11-23T12:46:02.070851+00:00",
          "guidedShots":[{"title":"B1 West Sidewalk","shot":{"id":"\(UUID())"}}]
        }
        """.utf8)
        let mode = try AppState.decodeSnapshotSessionMode(from: raw)
        XCTAssertEqual(mode.sessionID, sessionID)
        XCTAssertEqual(mode.propertyID, propertyID)
        XCTAssertEqual(mode.orgID, orgID)
        XCTAssertEqual(mode.sessionType, .fullDocumentation)
        XCTAssertEqual(mode.fullDocumentationMode, .followUp)
    }

    private struct Fixture {
        var deviceAStore: LocalStore
        var deviceAAppState: AppState
        var deviceBStore: LocalStore
        var appState: AppState
        var deviceBDefaults: UserDefaults
        var orgID: UUID
        var property: Property
        var session: Session
        var shotID: UUID
        var issueID: UUID
        var guidedID: UUID
        var row: AppState.SessionSnapshotUploadRow
        var object: AppState.SessionSnapshotStorageObject
    }

    private func makeTempStorageRoot(_ label: String) throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ScoutCapture-2C28-\(label)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private func makeDefaults() -> UserDefaults {
        let defaults = UserDefaults(suiteName: "ScoutCapture-2C28-\(UUID().uuidString)") ?? .standard
        defaults.set(true, forKey: "session_snapshot_shadow_write_enabled")
        return defaults
    }

    private func environment() -> [String: String] {
        [
            "SCOUTCAPTURE_SUPABASE_URL": "http://127.0.0.1:54321",
            "SCOUTCAPTURE_SUPABASE_ANON_KEY": "local-anon-key"
        ]
    }

    private func makeFixture(
        generatedAt: Date = Date(timeIntervalSinceReferenceDate: 1_000),
        rows: ((AppState.SessionSnapshotUploadRow) -> [AppState.SessionSnapshotUploadRow])? = nil,
        payloadData: ((AppState.SessionSnapshotStorageObject) -> Data)? = nil,
        draftOriginalData: Data? = nil,
        downloadedDraftOriginalData: Data? = nil,
        draftOriginalDownloadError: Error? = nil,
        draftOriginalDownloadOverride: AppState.SessionSnapshotMediaDownloadOverride? = nil,
        ordinaryGuided: Bool = false,
        sourceCaptureProfile: CaptureProfile? = nil,
        sessionReadRepository: (any SessionReadRepository)? = nil
    ) throws -> Fixture {
        let orgID = UUID()
        let propertyID = UUID()
        let sessionID = UUID()
        let shotID = UUID()
        let issueID = UUID()
        let guidedID = UUID()

        let deviceAStore = LocalStore(testStorageRootURL: try makeTempStorageRoot("A"))
        _ = try deviceAStore.createOrganization(Organization(id: orgID, name: "2C28 Org"))
        let propertyA = try deviceAStore.createProperty(Property(id: propertyID, orgId: orgID, name: "2C28 Property"))
        let session = try deviceAStore.upsertSession(
            Session(
                id: sessionID,
                propertyID: propertyID,
                startedAt: Date(timeIntervalSinceReferenceDate: 100),
                status: draftOriginalData == nil ? .completed : .draft,
                endedAt: draftOriginalData == nil ? Date(timeIntervalSinceReferenceDate: 200) : nil,
                exportedAt: nil,
                isSealed: draftOriginalData == nil,
                firstDeliveredAt: nil,
                reExportExpiresAt: nil,
                notes: draftOriginalData == nil ? nil : "Draft session note"
            )
        )
        try saveMetadata(
            store: deviceAStore,
            property: propertyA,
            session: session,
            orgID: orgID,
            shotID: shotID,
            issueID: issueID,
            guidedID: guidedID,
            shotUpdatedAt: Date(timeIntervalSinceReferenceDate: 130),
            issueLastSeenAt: Date(timeIntervalSinceReferenceDate: 130),
            guidedShotCapturedAt: Date(timeIntervalSinceReferenceDate: 120),
            note: "snapshot metadata hydration test",
            guidedTitle: "North overview",
            ordinaryGuided: ordinaryGuided
        )
        if let sourceCaptureProfile {
            var metadata = try deviceAStore.loadSessionMetadata(
                propertyID: propertyID, sessionID: sessionID
            )
            metadata.captureProfile = sourceCaptureProfile.rawValue
            try deviceAStore.saveSessionMetadataAtomically(
                propertyID: propertyID, sessionID: sessionID, metadata: metadata
            )
        }
        if let draftOriginalData {
            let original = deviceAStore.sessionFolderURL(
                propertyID: propertyID, sessionID: sessionID
            ).appendingPathComponent("Originals/missing-original.jpg")
            try FileManager.default.createDirectory(
                at: original.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try draftOriginalData.write(to: original, options: [.atomic])
            let checksum = SHA256.hash(data: draftOriginalData)
                .map { String(format: "%02x", $0) }.joined()
            try deviceAStore.updateShotStorageMetadata(
                propertyID: propertyID, sessionID: sessionID, shotID: shotID
            ) { shot in
                shot.storageBucket = "scoutcapture-originals"
                shot.storagePath = "sessions/\(sessionID.uuidString.lowercased())/shots/\(shotID.uuidString.lowercased())/missing-original.jpg"
                shot.checksumSHA256 = checksum
                shot.byteSize = draftOriginalData.count
                shot.uploadState = "uploaded"
            }
        }

        let artifactAppState = AppState(
            localStore: deviceAStore,
            userDefaults: makeDefaults(),
            environment: environment(),
            sessionSnapshotStorageUploadOverride: { _ in },
            sessionSnapshotRowInsertOverride: { _ in },
            disableCloudBackupForTests: true
        )
        let artifacts = try artifactAppState._debugMakeSessionSnapshotUploadArtifactsForTests(
            propertyID: propertyID,
            sessionID: sessionID,
            kind: draftOriginalData == nil ? .manual : .draft,
            generatedAt: generatedAt
        )

        let deviceBStore = LocalStore(testStorageRootURL: try makeTempStorageRoot("B"))
        _ = try deviceBStore.createOrganization(Organization(id: orgID, name: "2C28 Org"))
        let propertyB = try deviceBStore.createProperty(Property(id: propertyID, orgId: orgID, name: "2C28 Property"))
        let deviceBDefaults = makeDefaults()
        let appState = AppState(
            localStore: deviceBStore,
            userDefaults: deviceBDefaults,
            environment: environment(),
            sessionReadRepository: sessionReadRepository,
            sessionSnapshotRowsFetchOverride: { _, requestedPropertyID, requestedSessionID in
                XCTAssertEqual(requestedPropertyID, propertyID)
                XCTAssertNil(requestedSessionID)
                return rows?(artifacts.row) ?? [artifacts.row]
            },
            sessionSnapshotStorageDownloadOverride: { _, _ in
                payloadData?(artifacts.object) ?? artifacts.object.payloadData
            },
            sessionSnapshotMediaDownloadOverride: { bucket, path in
                XCTAssertEqual(bucket, "scoutcapture-originals")
                XCTAssertTrue(path.contains(shotID.uuidString.lowercased()))
                if let draftOriginalDownloadOverride {
                    return try await draftOriginalDownloadOverride(bucket, path)
                }
                if let draftOriginalDownloadError { throw draftOriginalDownloadError }
                return downloadedDraftOriginalData ?? draftOriginalData ?? Data()
            },
            disableCloudBackupForTests: true
        )
        appState.selectedPropertyID = propertyID
        appState._debugSetOrganizationContextForTests(
            memberships: [ActiveOrganizationMembership(id: orgID, name: "2C28 Org", role: "admin")],
            activeOrganizationID: orgID,
            ready: true
        )
        appState._debugRefreshPropertiesLocallyForTests()

        return Fixture(
            deviceAStore: deviceAStore,
            deviceAAppState: artifactAppState,
            deviceBStore: deviceBStore,
            appState: appState,
            deviceBDefaults: deviceBDefaults,
            orgID: orgID,
            property: propertyB,
            session: session,
            shotID: shotID,
            issueID: issueID,
            guidedID: guidedID,
            row: artifacts.row,
            object: artifacts.object
        )
    }

    private func saveMetadata(
        store: LocalStore,
        property: Property,
        session: Session,
        orgID: UUID,
        shotID: UUID,
        issueID: UUID,
        guidedID: UUID,
        shotUpdatedAt: Date,
        issueLastSeenAt: Date,
        guidedShotCapturedAt: Date,
        note: String,
        guidedTitle: String,
        ordinaryGuided: Bool = false
    ) throws {
        let shot = ShotMetadata(
            shotID: shotID,
            propertyID: property.id,
            sessionID: session.id,
            createdAt: Date(timeIntervalSinceReferenceDate: 120),
            updatedAt: shotUpdatedAt,
            building: "A",
            elevation: "North",
            detailType: "Overview",
            angleIndex: 1,
            shotKey: "a-north-overview-1",
            isGuided: true,
            isFlagged: !ordinaryGuided,
            issueID: ordinaryGuided ? nil : issueID,
            issueStatus: ordinaryGuided ? nil : "active",
            noteText: note,
            noteCategory: "general",
            originalFilename: "missing-original.jpg",
            originalRelativePath: "Originals/missing-original.jpg",
            originalByteSize: 123,
            storageBucket: "media",
            storagePath: "remote/media/path.jpg",
            checksumSHA256: String(repeating: "a", count: 64),
            byteSize: 123,
            stampedFilename: nil,
            stampedRelativePath: nil,
            captureMode: nil,
            lens: nil,
            exifOrientation: nil,
            latitude: nil,
            longitude: nil,
            accuracyMeters: nil,
            imageWidth: nil,
            imageHeight: nil
        )
        let issue = IssueMetadata(
            issueID: issueID,
            issueStatus: "active",
            currentReason: note,
            firstSeenAt: Date(timeIntervalSinceReferenceDate: 120),
            lastSeenAt: issueLastSeenAt,
            lastCaptureSessionId: session.id,
            detailNote: note,
            shotKey: shot.shotKey
        )
        let guided = GuidedShot(
            id: guidedID,
            title: guidedTitle,
            building: "A",
            targetElevation: "North",
            detailType: "Overview",
            angleIndex: 1,
            referenceImagePath: "References/reference.jpg",
            shot: Shot(id: shotID, capturedAt: guidedShotCapturedAt),
            isCompleted: true
        )
        let metadata = SessionMetadata(
            schemaVersion: 12,
            propertyID: property.id,
            sessionID: session.id,
            orgID: orgID,
            propertyNameAtCapture: property.name,
            propertyNameAtExport: nil,
            startedAt: session.startedAt,
            endedAt: session.endedAt,
            status: session.status,
            isBaselineSession: false,
            exportedAt: session.exportedAt,
            isSealed: session.isSealed,
            firstDeliveredAt: session.firstDeliveredAt,
            reExportExpiresAt: session.reExportExpiresAt,
            appVersion: "test-app",
            deviceModel: "test-device",
            osVersion: "test-os",
            shots: [shot],
            issues: [issue],
            guidedShots: [guided]
        )
        try store.saveSessionMetadataAtomically(propertyID: property.id, sessionID: session.id, metadata: metadata)
    }

    private func seedDeviceBMetadata(
        fixture: Fixture,
        shotUpdatedAt: Date,
        issueLastSeenAt: Date,
        guidedShotCapturedAt: Date,
        note: String,
        guidedTitle: String,
        ordinaryGuided: Bool = false
    ) throws {
        _ = try fixture.deviceBStore.upsertSession(fixture.session)
        try saveMetadata(
            store: fixture.deviceBStore,
            property: fixture.property,
            session: fixture.session,
            orgID: fixture.orgID,
            shotID: fixture.shotID,
            issueID: fixture.issueID,
            guidedID: fixture.guidedID,
            shotUpdatedAt: shotUpdatedAt,
            issueLastSeenAt: issueLastSeenAt,
            guidedShotCapturedAt: guidedShotCapturedAt,
            note: note,
            guidedTitle: guidedTitle,
            ordinaryGuided: ordinaryGuided
        )
    }

    func testAnotherSessionsDraftPhotoDoesNotBecomeGuidedReference() throws {
        let fixture = try makeFixture()
        let oldDraft = try fixture.deviceBStore.upsertSession(Session(
            propertyID: fixture.property.id,
            startedAt: Date(timeIntervalSinceReferenceDate: 50),
            status: .draft
        ))
        _ = try fixture.deviceBStore.upsertSession(fixture.session)

        let oldShotID = UUID()
        let oldOverview = GuidedShot(
            id: oldShotID,
            title: "A North Overview",
            building: "A",
            targetElevation: "North",
            detailType: "Overview",
            angleIndex: 1,
            shot: Shot(id: oldShotID, capturedAt: oldDraft.startedAt),
            isCompleted: true
        )
        let uploadedElevation = GuidedShot(
            id: fixture.shotID,
            title: "A North Elevation",
            building: "A",
            targetElevation: "North",
            detailType: "Elevation",
            angleIndex: 1,
            shot: Shot(id: fixture.shotID, capturedAt: fixture.session.startedAt),
            isCompleted: true
        )
        var oldMetadata = try fixture.deviceBStore.loadSessionMetadata(
            propertyID: fixture.property.id, sessionID: oldDraft.id
        )
        oldMetadata.guidedShots = [oldOverview]
        try fixture.deviceBStore.saveSessionMetadataAtomically(
            propertyID: fixture.property.id, sessionID: oldDraft.id, metadata: oldMetadata
        )
        var uploadedMetadata = try fixture.deviceBStore.loadSessionMetadata(
            propertyID: fixture.property.id, sessionID: fixture.session.id
        )
        uploadedMetadata.guidedShots = [uploadedElevation]
        try fixture.deviceBStore.saveSessionMetadataAtomically(
            propertyID: fixture.property.id, sessionID: fixture.session.id, metadata: uploadedMetadata
        )
        try fixture.deviceBStore.saveGuidedShots(
            [oldOverview, uploadedElevation], propertyID: fixture.property.id
        )

        let nextSession = fixture.appState.fastRuntimePreviewSideControlPayload(
            propertyID: fixture.property.id,
            sessionType: .fullDocumentation,
            currentSessionID: UUID()
        )
        XCTAssertEqual(nextSession.guidedShots.map(\.id), [fixture.shotID])
        let nextAngles = fixture.appState.fastRuntimePropertyAngleReservations(
            propertyID: fixture.property.id,
            currentSessionID: UUID()
        )
        XCTAssertEqual(Set(nextAngles.map(\.detailType)), Set(["Elevation"]))

        let originalDraft = fixture.appState.fastRuntimePreviewSideControlPayload(
            propertyID: fixture.property.id,
            sessionType: .fullDocumentation,
            currentSessionID: oldDraft.id
        )
        XCTAssertEqual(Set(originalDraft.guidedShots.map(\.id)), Set([oldShotID, fixture.shotID]))
        XCTAssertEqual(try fixture.deviceBStore.fetchGuidedShots(propertyID: fixture.property.id).count, 2)
    }

    func testDraftCheckpointKeepsVerifiedPhotoAndReturnsPendingGuidedPhotoToTask() async throws {
        let fixture = try makeFixture(draftOriginalData: Data("cloud original".utf8))
        var metadata = try fixture.deviceAStore.loadSessionMetadata(
            propertyID: fixture.property.id, sessionID: fixture.session.id
        )
        let secondID = UUID()
        let secondOriginal = Data("second cloud original".utf8)
        let secondURL = fixture.deviceAStore.sessionFolderURL(
            propertyID: fixture.property.id, sessionID: fixture.session.id
        ).appendingPathComponent("Originals/second.jpg")
        try FileManager.default.createDirectory(
            at: secondURL.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try secondOriginal.write(to: secondURL, options: [.atomic])
        let secondChecksum = SHA256.hash(data: secondOriginal)
            .map { String(format: "%02x", $0) }.joined()
        metadata.shots.append(ShotMetadata(
            shotID: secondID, propertyID: fixture.property.id, sessionID: fixture.session.id,
            createdAt: Date(), updatedAt: Date(), building: "A", elevation: "East",
            detailType: "Overview", angleIndex: 2, shotKey: "a-east-overview-2",
            isGuided: true, isFlagged: false, issueID: nil, issueStatus: nil,
            noteText: nil, noteCategory: nil, originalFilename: "second.jpg",
            originalRelativePath: "Originals/second.jpg", originalByteSize: secondOriginal.count,
            storageBucket: "scoutcapture-originals",
            storagePath: "sessions/\(fixture.session.id.uuidString.lowercased())/shots/\(secondID.uuidString.lowercased())/second.jpg",
            checksumSHA256: secondChecksum, byteSize: secondOriginal.count,
            uploadState: "uploaded", stampedFilename: nil, stampedRelativePath: nil,
            captureMode: nil, lens: nil, exifOrientation: nil, latitude: nil,
            longitude: nil, accuracyMeters: nil, imageWidth: nil, imageHeight: nil
        ))
        metadata.guidedShots.append(GuidedShot(
            title: "East overview", shot: Shot(id: secondID), isCompleted: true
        ))
        let pendingID = UUID()
        metadata.shots.append(ShotMetadata(
            shotID: pendingID, propertyID: fixture.property.id, sessionID: fixture.session.id,
            createdAt: Date(), updatedAt: Date(), building: "A", elevation: "West",
            detailType: "Overview", angleIndex: 3, shotKey: "a-west-overview-3",
            isGuided: true, isFlagged: false, issueID: nil, issueStatus: nil,
            noteText: nil, noteCategory: nil, originalFilename: "pending.jpg",
            originalRelativePath: "Originals/pending.jpg", originalByteSize: 120,
            stampedFilename: nil, stampedRelativePath: nil, captureMode: nil,
            lens: nil, exifOrientation: nil, latitude: nil, longitude: nil,
            accuracyMeters: nil, imageWidth: nil, imageHeight: nil
        ))
        let pendingTaskID = UUID()
        metadata.guidedShots.append(GuidedShot(
            id: pendingTaskID, title: "West overview", shot: Shot(id: pendingID),
            isCompleted: true
        ))
        try fixture.deviceAStore.saveSessionMetadataAtomically(
            propertyID: fixture.property.id, sessionID: fixture.session.id, metadata: metadata
        )

        let artifacts = try fixture.deviceAAppState._debugMakeSessionSnapshotUploadArtifactsForTests(
            propertyID: fixture.property.id, sessionID: fixture.session.id,
            kind: .draft, trigger: "auto_draft_checkpoint"
        )
        let json = try XCTUnwrap(JSONSerialization.jsonObject(
            with: artifacts.object.payloadData
        ) as? [String: Any])
        let raw = try XCTUnwrap(json["rawSessionJSON"] as? String)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let cloud = try decoder.decode(SessionMetadata.self, from: Data(raw.utf8))
        XCTAssertEqual(artifacts.row.shotCount, 2)
        XCTAssertEqual(artifacts.row.supabaseStorageMetadataCount, 2)
        XCTAssertEqual(cloud.shots.map(\.shotID), [fixture.shotID, secondID])
        XCTAssertNil(cloud.guidedShots.first(where: { $0.id == pendingTaskID })?.shot)
        XCTAssertEqual(cloud.guidedShots.first(where: { $0.id == pendingTaskID })?.isCompleted, false)
        XCTAssertEqual(metadata.shots.count, 3, "The phone keeps its pending original for retry")

        let newStore = LocalStore(testStorageRootURL: try makeTempStorageRoot("partial-restore"))
        _ = try newStore.createOrganization(Organization(id: fixture.orgID, name: "2C28 Org"))
        _ = try newStore.createProperty(Property(
            id: fixture.property.id, orgId: fixture.orgID, name: fixture.property.name
        ))
        let restoredApp = AppState(
            localStore: newStore, userDefaults: makeDefaults(), environment: environment(),
            sessionSnapshotRowsFetchOverride: { _, propertyID, sessionID in
                XCTAssertEqual(propertyID, fixture.property.id)
                XCTAssertNil(sessionID)
                return [artifacts.row]
            },
            sessionSnapshotStorageDownloadOverride: { _, _ in artifacts.object.payloadData },
            sessionSnapshotMediaDownloadOverride: { _, path in
                path.contains(secondID.uuidString.lowercased())
                    ? secondOriginal : Data("cloud original".utf8)
            },
            disableCloudBackupForTests: true
        )
        defer { restoredApp.shutdown() }
        restoredApp._debugSetOrganizationContextForTests(
            memberships: [ActiveOrganizationMembership(
                id: fixture.orgID, name: "2C28 Org", role: "admin"
            )], activeOrganizationID: fixture.orgID, ready: true
        )
        restoredApp._debugRefreshPropertiesLocallyForTests()
        let outcome = await restoredApp.hydrateMetadataFromLatestVerifiedSessionSnapshotForPropertyOpen(
            propertyID: fixture.property.id, activeOrganizationID: fixture.orgID
        )
        XCTAssertTrue(outcome.allowed, outcome.blockedReason ?? "")
        let restored = try newStore.loadSessionMetadata(
            propertyID: fixture.property.id, sessionID: fixture.session.id
        )
        XCTAssertEqual(restored.shots.map(\.shotID), [fixture.shotID, secondID])
        XCTAssertNil(restored.guidedShots.first(where: { $0.id == pendingTaskID })?.shot)
        XCTAssertEqual(restored.guidedShots.first(where: { $0.id == pendingTaskID })?.isCompleted, false)
    }

    func testDraftCheckpointPreservesPendingTaskWhenNoPhotoUploaded() async throws {
        let fixture = try makeFixture(draftOriginalData: Data("local only".utf8))
        try fixture.deviceAStore.updateShotStorageMetadata(
            propertyID: fixture.property.id, sessionID: fixture.session.id, shotID: fixture.shotID
        ) { shot in
            shot.uploadState = "failed"
            shot.storageBucket = nil
            shot.storagePath = nil
            shot.checksumSHA256 = nil
        }
        let artifacts = try fixture.deviceAAppState._debugMakeSessionSnapshotUploadArtifactsForTests(
            propertyID: fixture.property.id, sessionID: fixture.session.id,
            kind: .draft, trigger: "auto_draft_checkpoint"
        )
        XCTAssertEqual(artifacts.row.shotCount, 0)
        XCTAssertEqual(artifacts.row.mediaManifestCount, 0)
        XCTAssertEqual(artifacts.row.guidedCount, 1)

        let newStore = LocalStore(testStorageRootURL: try makeTempStorageRoot("zero-photo"))
        _ = try newStore.createOrganization(Organization(id: fixture.orgID, name: "2C28 Org"))
        _ = try newStore.createProperty(Property(
            id: fixture.property.id, orgId: fixture.orgID, name: fixture.property.name
        ))
        let restoredApp = AppState(
            localStore: newStore, userDefaults: makeDefaults(), environment: environment(),
            sessionSnapshotRowsFetchOverride: { _, _, _ in [artifacts.row] },
            sessionSnapshotStorageDownloadOverride: { _, _ in artifacts.object.payloadData },
            sessionSnapshotMediaDownloadOverride: { _, _ in
                XCTFail("No original is cloud verified")
                return Data()
            },
            disableCloudBackupForTests: true
        )
        defer { restoredApp.shutdown() }
        restoredApp._debugSetOrganizationContextForTests(
            memberships: [ActiveOrganizationMembership(
                id: fixture.orgID, name: "2C28 Org", role: "admin"
            )], activeOrganizationID: fixture.orgID, ready: true
        )
        restoredApp._debugRefreshPropertiesLocallyForTests()
        let outcome = await restoredApp.hydrateMetadataFromLatestVerifiedSessionSnapshotForPropertyOpen(
            propertyID: fixture.property.id, activeOrganizationID: fixture.orgID
        )
        XCTAssertTrue(outcome.allowed, outcome.blockedReason ?? "")
        let restored = try newStore.loadSessionMetadata(
            propertyID: fixture.property.id, sessionID: fixture.session.id
        )
        XCTAssertTrue(restored.shots.isEmpty)
        XCTAssertNil(restored.guidedShots.first?.shot)
        XCTAssertEqual(restored.guidedShots.first?.isCompleted, false)
        XCTAssertEqual(try newStore.fetchSessions(propertyID: fixture.property.id).first?.notes,
                       "Draft session note")
    }

    func testDraftCheckpointRestoresPhotoAndProgressOnFreshDevice() async throws {
        let original = Data("verified draft original".utf8)
        let fixture = try makeFixture(draftOriginalData: original)

        let result = await fixture.appState.hydrateMetadataFromLatestVerifiedSessionSnapshotForPropertyOpen(
            propertyID: fixture.property.id,
            activeOrganizationID: fixture.orgID
        )

        XCTAssertTrue(result.allowed, result.blockedReason ?? "")
        let restored = try fixture.deviceBStore.loadSessionMetadata(
            propertyID: fixture.property.id, sessionID: fixture.session.id
        )
        let path = fixture.deviceBStore.sessionFolderURL(
            propertyID: fixture.property.id, sessionID: fixture.session.id
        ).appendingPathComponent("Originals/missing-original.jpg")
        XCTAssertEqual(try Data(contentsOf: path), original)
        XCTAssertEqual(restored.status, .draft)
        XCTAssertEqual(restored.shots.first?.noteText, "snapshot metadata hydration test")
        XCTAssertEqual(restored.issues.first?.currentReason, "snapshot metadata hydration test")
        XCTAssertEqual(restored.guidedShots.first?.shot?.imageLocalIdentifier, path.path)
        XCTAssertEqual(restored.startedAt, fixture.session.startedAt)
        let storedSession = try XCTUnwrap(
            fixture.deviceBStore.fetchSessions(propertyID: fixture.property.id).first
        )
        XCTAssertEqual(storedSession.startedAt, fixture.session.startedAt)
        XCTAssertEqual(storedSession.notes, "Draft session note")

        // The lightweight entry fallback must not turn older verified photos
        // into pending tasks by replacing the original session start with now.
        let resumed = try XCTUnwrap(fixture.appState.rebuildLightweightCurrentUserSessionShell(
            propertyID: fixture.property.id,
            sessionID: fixture.session.id,
            sessionType: .fullDocumentation
        ))
        XCTAssertEqual(resumed.startedAt, fixture.session.startedAt)
        XCTAssertEqual(fixture.appState.materialDraftCaptureCount(for: resumed), 1)
    }

    func testVerifiedDraftMoveCarriesSourceCaptureProfile() async throws {
        let fixture = try makeFixture(
            draftOriginalData: Data("verified draft original".utf8),
            sourceCaptureProfile: .commercial
        )
        let result = await fixture.appState.hydrateMetadataFromLatestVerifiedSessionSnapshotForPropertyOpen(
            propertyID: fixture.property.id,
            activeOrganizationID: fixture.orgID,
            allowVerifiedDraftMoveReplacement: true
        )
        XCTAssertTrue(result.allowed, result.blockedReason ?? "")
        XCTAssertEqual(result.captureProfile, CaptureProfile.commercial.rawValue)
    }

    func testRecoveredDraftRepairsResetStartBeforeGuidedEntry() async throws {
        let originalStart = Date(timeIntervalSinceReferenceDate: 100)
        let reader = DraftStartSessionReader(startedAt: originalStart)
        let fixture = try makeFixture(
            draftOriginalData: Data("verified draft original".utf8),
            sessionReadRepository: reader
        )
        let result = await fixture.appState.hydrateMetadataFromLatestVerifiedSessionSnapshotForPropertyOpen(
            propertyID: fixture.property.id,
            activeOrganizationID: fixture.orgID
        )
        XCTAssertTrue(result.allowed)
        var broken = try XCTUnwrap(
            fixture.deviceBStore.fetchSessions(propertyID: fixture.property.id).first
        )
        broken.startedAt = Date(timeIntervalSinceReferenceDate: 5_000)
        _ = try fixture.deviceBStore.upsertSession(broken)
        XCTAssertEqual(fixture.appState.materialDraftCaptureCount(for: broken), 0)

        await fixture.appState.repairRecoveredDraftStartIfNeeded(
            propertyID: fixture.property.id,
            sessionID: fixture.session.id
        )
        let repaired = try XCTUnwrap(
            fixture.deviceBStore.fetchSessions(propertyID: fixture.property.id).first
        )
        XCTAssertEqual(repaired.startedAt, originalStart)
        XCTAssertEqual(fixture.appState.materialDraftCaptureCount(for: repaired), 1)
        XCTAssertEqual(try fixture.deviceBStore.loadSessionMetadata(
            propertyID: fixture.property.id,
            sessionID: fixture.session.id
        ).startedAt, originalStart)
    }

    func testDraftCheckpointReturnsConfirmedMissingCloudOriginalToPending() async throws {
        let fixture = try makeFixture(
            draftOriginalData: Data("was uploaded".utf8),
            draftOriginalDownloadError: StorageError(statusCode: "404", message: "Object not found")
        )
        let result = await fixture.appState.hydrateMetadataFromLatestVerifiedSessionSnapshotForPropertyOpen(
            propertyID: fixture.property.id, activeOrganizationID: fixture.orgID
        )
        XCTAssertTrue(result.allowed, result.blockedReason ?? "")
        XCTAssertEqual(result.missingOriginalShotCount, 1)
        let restored = try fixture.deviceBStore.loadSessionMetadata(
            propertyID: fixture.property.id, sessionID: fixture.session.id
        )
        XCTAssertTrue(restored.shots.isEmpty)
        XCTAssertNil(restored.guidedShots.first?.shot)
        XCTAssertEqual(restored.guidedShots.first?.isCompleted, false)
    }

    func testDraftCheckpointKeepsVerifiedPhotoWhenTwoOtherOriginalsAreMissing() async throws {
        let firstOriginal = Data("first verified original".utf8)
        let fixture = try makeFixture(draftOriginalData: firstOriginal)
        var metadata = try fixture.deviceAStore.loadSessionMetadata(
            propertyID: fixture.property.id, sessionID: fixture.session.id
        )
        var missingShotIDs = Set<UUID>()
        var missingGuidedIDs = Set<UUID>()

        for angle in 2...3 {
            let shotID = UUID()
            let guidedID = UUID()
            let original = Data("missing original \(angle)".utf8)
            let filename = "angle-\(angle).jpg"
            let originalURL = fixture.deviceAStore.sessionFolderURL(
                propertyID: fixture.property.id, sessionID: fixture.session.id
            ).appendingPathComponent("Originals/\(filename)")
            try FileManager.default.createDirectory(
                at: originalURL.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try original.write(to: originalURL, options: [.atomic])
            let checksum = SHA256.hash(data: original)
                .map { String(format: "%02x", $0) }.joined()
            metadata.shots.append(ShotMetadata(
                shotID: shotID, propertyID: fixture.property.id, sessionID: fixture.session.id,
                createdAt: Date(), updatedAt: Date(), building: "A", elevation: "North",
                detailType: "Overview", angleIndex: angle, shotKey: "a-north-overview-\(angle)",
                isGuided: true, isFlagged: false, issueID: nil, issueStatus: nil,
                noteText: nil, noteCategory: nil, originalFilename: filename,
                originalRelativePath: "Originals/\(filename)", originalByteSize: original.count,
                storageBucket: "scoutcapture-originals",
                storagePath: "sessions/\(fixture.session.id.uuidString.lowercased())/shots/\(shotID.uuidString.lowercased())/\(filename)",
                checksumSHA256: checksum, byteSize: original.count, uploadState: "uploaded",
                stampedFilename: nil, stampedRelativePath: nil, captureMode: nil,
                lens: nil, exifOrientation: nil, latitude: nil, longitude: nil,
                accuracyMeters: nil, imageWidth: nil, imageHeight: nil
            ))
            metadata.guidedShots.append(GuidedShot(
                id: guidedID, title: "North overview angle \(angle)",
                shot: Shot(id: shotID), isCompleted: true
            ))
            missingShotIDs.insert(shotID)
            missingGuidedIDs.insert(guidedID)
        }
        try fixture.deviceAStore.saveSessionMetadataAtomically(
            propertyID: fixture.property.id, sessionID: fixture.session.id, metadata: metadata
        )
        let artifacts = try fixture.deviceAAppState._debugMakeSessionSnapshotUploadArtifactsForTests(
            propertyID: fixture.property.id, sessionID: fixture.session.id,
            kind: .draft, trigger: "auto_draft_checkpoint"
        )
        XCTAssertEqual(artifacts.row.shotCount, 3)
        XCTAssertEqual(artifacts.row.mediaManifestCount, 3)

        let newStore = LocalStore(testStorageRootURL: try makeTempStorageRoot("two-missing"))
        _ = try newStore.createOrganization(Organization(id: fixture.orgID, name: "2C28 Org"))
        _ = try newStore.createProperty(Property(
            id: fixture.property.id, orgId: fixture.orgID, name: fixture.property.name
        ))
        let restoredApp = AppState(
            localStore: newStore, userDefaults: makeDefaults(), environment: environment(),
            sessionSnapshotRowsFetchOverride: { _, _, _ in [artifacts.row] },
            sessionSnapshotStorageDownloadOverride: { _, _ in artifacts.object.payloadData },
            sessionSnapshotMediaDownloadOverride: { _, path in
                if missingShotIDs.contains(where: { path.contains($0.uuidString.lowercased()) }) {
                    throw StorageError(statusCode: "404", message: "Object not found")
                }
                return firstOriginal
            },
            disableCloudBackupForTests: true
        )
        defer { restoredApp.shutdown() }
        restoredApp._debugSetOrganizationContextForTests(
            memberships: [ActiveOrganizationMembership(
                id: fixture.orgID, name: "2C28 Org", role: "admin"
            )], activeOrganizationID: fixture.orgID, ready: true
        )
        restoredApp._debugRefreshPropertiesLocallyForTests()

        let outcome = await restoredApp.hydrateMetadataFromLatestVerifiedSessionSnapshotForPropertyOpen(
            propertyID: fixture.property.id, activeOrganizationID: fixture.orgID
        )
        XCTAssertTrue(outcome.allowed, outcome.blockedReason ?? "")
        XCTAssertEqual(outcome.hydratedShotCount, 1)
        XCTAssertEqual(outcome.missingOriginalShotCount, 2)
        let restored = try newStore.loadSessionMetadata(
            propertyID: fixture.property.id, sessionID: fixture.session.id
        )
        XCTAssertEqual(restored.shots.map(\.shotID), [fixture.shotID])
        XCTAssertEqual(restored.guidedShots.first(where: { $0.id == fixture.guidedID })?.isCompleted, true)
        for guidedID in missingGuidedIDs {
            XCTAssertNil(restored.guidedShots.first(where: { $0.id == guidedID })?.shot)
            XCTAssertEqual(restored.guidedShots.first(where: { $0.id == guidedID })?.isCompleted, false)
        }
        let firstPath = newStore.sessionFolderURL(
            propertyID: fixture.property.id, sessionID: fixture.session.id
        ).appendingPathComponent("Originals/missing-original.jpg")
        XCTAssertEqual(try Data(contentsOf: firstPath), firstOriginal)
    }

    func testDraftCheckpointRetriesAfterTransientOriginalDownloadFailure() async throws {
        let original = Data("verified draft original".utf8)
        var downloadAttempts = 0
        let fixture = try makeFixture(
            draftOriginalData: original,
            draftOriginalDownloadOverride: { _, _ in
                downloadAttempts += 1
                if downloadAttempts == 1 {
                    throw URLError(.notConnectedToInternet)
                }
                return original
            }
        )

        let first = await fixture.appState.hydrateMetadataFromLatestVerifiedSessionSnapshotForPropertyOpen(
            propertyID: fixture.property.id, activeOrganizationID: fixture.orgID
        )
        XCTAssertFalse(first.allowed)
        XCTAssertEqual(downloadAttempts, 1)
        XCTAssertTrue(try fixture.deviceBStore.fetchSessions(propertyID: fixture.property.id).isEmpty)

        let second = await fixture.appState.hydrateMetadataFromLatestVerifiedSessionSnapshotForPropertyOpen(
            propertyID: fixture.property.id, activeOrganizationID: fixture.orgID
        )
        XCTAssertTrue(second.allowed, second.blockedReason ?? "")
        XCTAssertEqual(downloadAttempts, 2)
        XCTAssertEqual(second.hydratedShotCount, 1)
        XCTAssertEqual(second.missingOriginalShotCount, 0)
        let restored = try fixture.deviceBStore.loadSessionMetadata(
            propertyID: fixture.property.id, sessionID: fixture.session.id
        )
        XCTAssertEqual(restored.shots.map(\.shotID), [fixture.shotID])
        XCTAssertEqual(restored.guidedShots.first?.isCompleted, true)
        let originalURL = fixture.deviceBStore.sessionFolderURL(
            propertyID: fixture.property.id, sessionID: fixture.session.id
        ).appendingPathComponent("Originals/missing-original.jpg")
        XCTAssertEqual(try Data(contentsOf: originalURL), original)
    }

    func testDraftCheckpointKeepsPermissionFailureBlocked() async throws {
        let fixture = try makeFixture(
            draftOriginalData: Data("was uploaded".utf8),
            draftOriginalDownloadError: StorageError(statusCode: "403", message: "Forbidden")
        )
        let result = await fixture.appState.hydrateMetadataFromLatestVerifiedSessionSnapshotForPropertyOpen(
            propertyID: fixture.property.id, activeOrganizationID: fixture.orgID
        )
        XCTAssertFalse(result.allowed)
        XCTAssertTrue(try fixture.deviceBStore.fetchSessions(propertyID: fixture.property.id).isEmpty)
    }

    func testDraftCheckpointRejectsCorruptOriginalOnFreshDevice() async throws {
        let fixture = try makeFixture(
            draftOriginalData: Data("verified draft original".utf8),
            downloadedDraftOriginalData: Data("corrupt original".utf8)
        )
        let result = await fixture.appState.hydrateMetadataFromLatestVerifiedSessionSnapshotForPropertyOpen(
            propertyID: fixture.property.id,
            activeOrganizationID: fixture.orgID
        )
        XCTAssertFalse(result.allowed)
        XCTAssertTrue(try fixture.deviceBStore.fetchSessions(propertyID: fixture.property.id).isEmpty)
    }

    func testPropertyOpenSnapshotRecallHydratesMissingSessionFlaggedAndGuidedMetadata() async throws {
        let fixture = try makeFixture()

        let result = await fixture.appState.hydrateMetadataFromLatestVerifiedSessionSnapshotForPropertyOpen(
            propertyID: fixture.property.id,
            activeOrganizationID: fixture.orgID
        )

        let sessions = try fixture.deviceBStore.fetchSessions(propertyID: fixture.property.id)
        let metadata = try fixture.deviceBStore.loadSessionMetadata(
            propertyID: fixture.property.id,
            sessionID: fixture.session.id
        )
        let observations = try fixture.deviceBStore.fetchObservations(propertyID: fixture.property.id)
        let guided = try fixture.deviceBStore.fetchGuidedShots(propertyID: fixture.property.id)
        let diagnostics = fixture.appState._debugLocalDiagnosticsForTests().sessionSnapshotUpload

        XCTAssertTrue(result.allowed)
        XCTAssertEqual(result.sourceSnapshotID, fixture.row.id)
        XCTAssertEqual(sessions.map(\.id), [fixture.session.id])
        XCTAssertEqual(metadata.shots.count, 1)
        XCTAssertEqual(observations.map(\.id), [fixture.issueID])
        XCTAssertEqual(metadata.guidedShots.map(\.id), [fixture.guidedID])
        XCTAssertTrue(guided.isEmpty) // The issue-linked photo belongs in Active, not Guided.
        XCTAssertNil(diagnostics.lastHydrationAt)
        XCTAssertNil(diagnostics.lastRestoreDiagnosticsAt)
    }

    func testNewerLocalMetadataIsPreserved() async throws {
        let fixture = try makeFixture(ordinaryGuided: true)
        try seedDeviceBMetadata(
            fixture: fixture,
            shotUpdatedAt: Date(timeIntervalSinceReferenceDate: 2_000),
            issueLastSeenAt: Date(timeIntervalSinceReferenceDate: 2_000),
            guidedShotCapturedAt: Date(timeIntervalSinceReferenceDate: 2_000),
            note: "newer local note",
            guidedTitle: "Newer local guided",
            ordinaryGuided: true
        )

        _ = await fixture.appState.hydrateMetadataFromLatestVerifiedSessionSnapshotForPropertyOpen(
            propertyID: fixture.property.id,
            activeOrganizationID: fixture.orgID
        )

        let metadata = try fixture.deviceBStore.loadSessionMetadata(
            propertyID: fixture.property.id,
            sessionID: fixture.session.id
        )

        XCTAssertEqual(metadata.shots.first?.noteText, "newer local note")
        XCTAssertEqual(metadata.issues.first?.detailNote, "newer local note")
        XCTAssertEqual(metadata.guidedShots.first?.title, "Newer local guided")
    }

    func testOlderLocalMetadataUpdatesFromSnapshot() async throws {
        let fixture = try makeFixture(ordinaryGuided: true)
        try seedDeviceBMetadata(
            fixture: fixture,
            shotUpdatedAt: Date(timeIntervalSinceReferenceDate: 10),
            issueLastSeenAt: Date(timeIntervalSinceReferenceDate: 10),
            guidedShotCapturedAt: Date(timeIntervalSinceReferenceDate: 10),
            note: "older local note",
            guidedTitle: "Older local guided",
            ordinaryGuided: true
        )

        _ = await fixture.appState.hydrateMetadataFromLatestVerifiedSessionSnapshotForPropertyOpen(
            propertyID: fixture.property.id,
            activeOrganizationID: fixture.orgID
        )

        let metadata = try fixture.deviceBStore.loadSessionMetadata(
            propertyID: fixture.property.id,
            sessionID: fixture.session.id
        )
        let guided = try fixture.deviceBStore.fetchGuidedShots(propertyID: fixture.property.id)

        XCTAssertEqual(metadata.shots.first?.noteText, "snapshot metadata hydration test")
        XCTAssertEqual(metadata.issues.first?.detailNote, "snapshot metadata hydration test")
        XCTAssertEqual(metadata.guidedShots.first?.title, "North overview")
        XCTAssertEqual(guided.first?.title, "North overview")
    }

    func testFutureReExportDeadlineDoesNotMakeLocalMetadataNewerThanSnapshot() async throws {
        let fixture = try makeFixture()
        try seedDeviceBMetadata(
            fixture: fixture,
            shotUpdatedAt: Date(timeIntervalSinceReferenceDate: 10),
            issueLastSeenAt: Date(timeIntervalSinceReferenceDate: 10),
            guidedShotCapturedAt: Date(timeIntervalSinceReferenceDate: 10),
            note: "older local note",
            guidedTitle: "Older local guided"
        )
        let deadline = Date(timeIntervalSinceReferenceDate: 10_000)
        var session = fixture.session
        session.reExportExpiresAt = deadline
        _ = try fixture.deviceBStore.upsertSession(session)
        var metadata = try fixture.deviceBStore.loadSessionMetadata(
            propertyID: fixture.property.id,
            sessionID: session.id
        )
        metadata.reExportExpiresAt = deadline
        try fixture.deviceBStore.saveSessionMetadataAtomically(
            propertyID: fixture.property.id,
            sessionID: session.id,
            metadata: metadata
        )

        let result = await fixture.appState.hydrateMetadataFromLatestVerifiedSessionSnapshotForPropertyOpen(
            propertyID: fixture.property.id,
            activeOrganizationID: fixture.orgID
        )

        XCTAssertTrue(result.allowed)
        let hydrated = try fixture.deviceBStore.loadSessionMetadata(
            propertyID: fixture.property.id,
            sessionID: session.id
        )
        XCTAssertEqual(hydrated.shots.first?.noteText, "snapshot metadata hydration test")
        XCTAssertEqual(hydrated.guidedShots.first?.title, "North overview")
    }

    func testVerifiedNewerSnapshotRemovesStaleLocalOnlyPhotoAndSessionGuidedRow() async throws {
        let fixture = try makeFixture()
        try seedDeviceBMetadata(
            fixture: fixture,
            shotUpdatedAt: Date(timeIntervalSinceReferenceDate: 130),
            issueLastSeenAt: Date(timeIntervalSinceReferenceDate: 130),
            guidedShotCapturedAt: Date(timeIntervalSinceReferenceDate: 120),
            note: "older local note",
            guidedTitle: "Older local guided"
        )
        let staleShotID = UUID()
        let staleGuidedID = UUID()
        let staleShot = ShotMetadata(
            shotID: staleShotID,
            propertyID: fixture.property.id,
            sessionID: fixture.session.id,
            createdAt: Date(timeIntervalSinceReferenceDate: 120),
            updatedAt: Date(timeIntervalSinceReferenceDate: 130),
            building: "A",
            elevation: "South",
            detailType: "Old photo",
            angleIndex: 1,
            shotKey: "a-south-old-photo-1",
            isGuided: true,
            isFlagged: false,
            issueID: nil,
            issueStatus: nil,
            noteText: nil,
            noteCategory: nil,
            originalFilename: "stale.jpg",
            originalRelativePath: "Originals/stale.jpg",
            originalByteSize: 123,
            storageBucket: "media",
            storagePath: "remote/stale.jpg",
            stampedFilename: nil,
            stampedRelativePath: nil,
            captureMode: nil,
            lens: nil,
            exifOrientation: nil,
            latitude: nil,
            longitude: nil,
            accuracyMeters: nil,
            imageWidth: nil,
            imageHeight: nil
        )
        let staleGuided = GuidedShot(
            id: staleGuidedID,
            title: "Old photo",
            building: "A",
            targetElevation: "South",
            detailType: "Old photo",
            angleIndex: 1,
            shot: Shot(id: staleShotID, capturedAt: staleShot.createdAt),
            isCompleted: true
        )
        var metadata = try fixture.deviceBStore.loadSessionMetadata(
            propertyID: fixture.property.id,
            sessionID: fixture.session.id
        )
        metadata.shots.append(staleShot)
        metadata.guidedShots.append(staleGuided)
        try fixture.deviceBStore.saveSessionMetadataAtomically(
            propertyID: fixture.property.id,
            sessionID: fixture.session.id,
            metadata: metadata
        )
        try fixture.deviceBStore.saveGuidedShotsForFastCapture(
            metadata.guidedShots,
            propertyID: fixture.property.id
        )

        let result = await fixture.appState.hydrateMetadataFromLatestVerifiedSessionSnapshotForPropertyOpen(
            propertyID: fixture.property.id,
            activeOrganizationID: fixture.orgID
        )

        XCTAssertTrue(result.allowed)
        let hydrated = try fixture.deviceBStore.loadSessionMetadata(
            propertyID: fixture.property.id,
            sessionID: fixture.session.id
        )
        XCTAssertEqual(hydrated.shots.map(\.shotID), [fixture.shotID])
        XCTAssertEqual(hydrated.guidedShots.map(\.id), [fixture.guidedID])

        // A later ordinary shots-table refresh may still contain this older
        // row. It must not undo the verified final snapshot's repair.
        let staleRemoteJSON = """
        [{
          "id": "\(staleShotID.uuidString)",
          "org_id": "\(fixture.orgID.uuidString)",
          "property_id": "\(fixture.property.id.uuidString)",
          "session_id": "\(fixture.session.id.uuidString)",
          "created_at": "2001-01-01T00:02:00Z",
          "updated_at": "2001-01-01T00:02:10Z",
          "building": "A",
          "elevation": "South",
          "detail_type": "Old photo",
          "angle_index": 1,
          "is_guided": true,
          "is_flagged": false,
          "storage_bucket": "media",
          "storage_path": "remote/stale.jpg"
        }]
        """
        XCTAssertEqual(
            fixture.appState._debugApplyRemoteShotMetadataJSONForTests(
                staleRemoteJSON,
                propertyID: fixture.property.id,
                sessionID: fixture.session.id
            ),
            1
        )
        let afterOrdinaryRefresh = try fixture.deviceBStore.loadSessionMetadata(
            propertyID: fixture.property.id,
            sessionID: fixture.session.id
        )
        XCTAssertEqual(afterOrdinaryRefresh.shots.map(\.shotID), [fixture.shotID])

        let relaunchedAppState = AppState(
            localStore: fixture.deviceBStore,
            userDefaults: fixture.deviceBDefaults,
            environment: environment(),
            disableCloudBackupForTests: true
        )
        XCTAssertEqual(
            relaunchedAppState._debugApplyRemoteShotMetadataJSONForTests(
                staleRemoteJSON,
                propertyID: fixture.property.id,
                sessionID: fixture.session.id
            ),
            1
        )
        let afterRelaunch = try fixture.deviceBStore.loadSessionMetadata(
            propertyID: fixture.property.id,
            sessionID: fixture.session.id
        )
        XCTAssertEqual(afterRelaunch.shots.map(\.shotID), [fixture.shotID])
    }

    func testPendingLocalSessionMutationPreventsSnapshotReplacement() async throws {
        let fixture = try makeFixture()
        try seedDeviceBMetadata(
            fixture: fixture,
            shotUpdatedAt: Date(timeIntervalSinceReferenceDate: 10),
            issueLastSeenAt: Date(timeIntervalSinceReferenceDate: 10),
            guidedShotCapturedAt: Date(timeIntervalSinceReferenceDate: 10),
            note: "unsent local note",
            guidedTitle: "Unsent local guided"
        )
        _ = try fixture.deviceBStore.appendQueuedMutation(LocalStore.QueuedMutation(
            entityType: "shot",
            entityID: fixture.shotID,
            organizationID: fixture.orgID,
            propertyID: fixture.property.id,
            sessionID: fixture.session.id,
            operation: "upsert_shot",
            payloadData: Data(),
            idempotencyKey: "pending-shot-\(fixture.shotID.uuidString)"
        ))

        let result = await fixture.appState.hydrateMetadataFromLatestVerifiedSessionSnapshotForPropertyOpen(
            propertyID: fixture.property.id,
            activeOrganizationID: fixture.orgID
        )

        XCTAssertFalse(result.allowed)
        let metadata = try fixture.deviceBStore.loadSessionMetadata(
            propertyID: fixture.property.id,
            sessionID: fixture.session.id
        )
        XCTAssertEqual(metadata.shots.first?.noteText, "unsent local note")
    }

    func testDuplicateHydrationDoesNotDuplicateSessions() async throws {
        let fixture = try makeFixture(ordinaryGuided: true)

        _ = await fixture.appState.hydrateMetadataFromLatestVerifiedSessionSnapshotForPropertyOpen(
            propertyID: fixture.property.id,
            activeOrganizationID: fixture.orgID
        )
        _ = await fixture.appState.hydrateMetadataFromLatestVerifiedSessionSnapshotForPropertyOpen(
            propertyID: fixture.property.id,
            activeOrganizationID: fixture.orgID
        )

        XCTAssertEqual(try fixture.deviceBStore.fetchSessions(propertyID: fixture.property.id).count, 1)
        XCTAssertEqual(try fixture.deviceBStore.fetchGuidedShots(propertyID: fixture.property.id).count, 1)
        XCTAssertEqual(try fixture.deviceBStore.fetchObservations(propertyID: fixture.property.id).count, 0)
    }

    func testGuidedMetadataRestoresWithoutMedia() async throws {
        let fixture = try makeFixture()
        let mediaURL = fixture.deviceBStore
            .sessionJSONURL(propertyID: fixture.property.id, sessionID: fixture.session.id)
            .deletingLastPathComponent()
            .appendingPathComponent("Originals/missing-original.jpg")

        _ = await fixture.appState.hydrateMetadataFromLatestVerifiedSessionSnapshotForPropertyOpen(
            propertyID: fixture.property.id,
            activeOrganizationID: fixture.orgID
        )

        let metadata = try fixture.deviceBStore.loadSessionMetadata(
            propertyID: fixture.property.id,
            sessionID: fixture.session.id
        )
        XCTAssertEqual(metadata.guidedShots.count, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: mediaURL.path))
        XCTAssertNil(fixture.appState._debugLocalDiagnosticsForTests().sessionSnapshotUpload.lastMediaRetrievalAt)
    }

    func testGuidedPresentationRecoversRowsFromCurrentSessionMetadataAfterRemoteConvergence() async throws {
        let fixture = try makeFixture()
        _ = try fixture.deviceBStore.upsertSession(fixture.session)
        try saveMetadata(
            store: fixture.deviceBStore,
            property: fixture.property,
            session: fixture.session,
            orgID: fixture.orgID,
            shotID: fixture.shotID,
            issueID: fixture.issueID,
            guidedID: fixture.guidedID,
            shotUpdatedAt: Date(timeIntervalSinceReferenceDate: 130),
            issueLastSeenAt: Date(timeIntervalSinceReferenceDate: 130),
            guidedShotCapturedAt: Date(timeIntervalSinceReferenceDate: 120),
            note: "current remote metadata",
            guidedTitle: "stale snapshot guided",
            ordinaryGuided: true
        )
        var metadata = try fixture.deviceBStore.loadSessionMetadata(
            propertyID: fixture.property.id,
            sessionID: fixture.session.id
        )
        metadata.guidedShots = []
        try fixture.deviceBStore.saveSessionMetadataAtomically(
            propertyID: fixture.property.id,
            sessionID: fixture.session.id,
            metadata: metadata
        )

        let recovered = GuidedCurrentSessionRecoveryUseCase().recover(
            from: metadata,
            session: fixture.session,
            sessionFolderURL: fixture.deviceBStore.sessionFolderURL(
                propertyID: fixture.property.id,
                sessionID: fixture.session.id
            )
        )

        XCTAssertEqual(recovered.map(\.id), [fixture.shotID])
        XCTAssertEqual(recovered.first?.title, "A N Overview")
        XCTAssertEqual(recovered.first?.shot?.id, fixture.shotID)
        XCTAssertEqual(recovered.first?.shot?.note, "current remote metadata")
    }

    func testMissingGuidedOriginalSchedulesCurrentSessionOperationalMediaHydration() async throws {
        let fixture = try makeFixture()
        _ = try fixture.deviceBStore.upsertSession(fixture.session)
        try saveMetadata(
            store: fixture.deviceBStore,
            property: fixture.property,
            session: fixture.session,
            orgID: fixture.orgID,
            shotID: fixture.shotID,
            issueID: fixture.issueID,
            guidedID: fixture.guidedID,
            shotUpdatedAt: Date(timeIntervalSinceReferenceDate: 130),
            issueLastSeenAt: Date(timeIntervalSinceReferenceDate: 130),
            guidedShotCapturedAt: Date(timeIntervalSinceReferenceDate: 120),
            note: "missing current guided original",
            guidedTitle: "North overview",
            ordinaryGuided: true
        )
        let metadata = try fixture.deviceBStore.loadSessionMetadata(
            propertyID: fixture.property.id,
            sessionID: fixture.session.id
        )

        let missingRequests = GuidedCurrentMediaHydrationPlan().requests(
            propertyID: fixture.property.id,
            sessionID: fixture.session.id,
            metadata: metadata,
            localMediaExists: { _ in false }
        )
        let existingRequests = GuidedCurrentMediaHydrationPlan().requests(
            propertyID: fixture.property.id,
            sessionID: fixture.session.id,
            metadata: metadata,
            localMediaExists: { _ in true }
        )

        XCTAssertEqual(missingRequests.count, 1)
        XCTAssertEqual(missingRequests.first?.propertyID, fixture.property.id)
        XCTAssertEqual(missingRequests.first?.sessionID, fixture.session.id)
        XCTAssertEqual(missingRequests.first?.shotID, fixture.shotID)
        XCTAssertEqual(missingRequests.first?.relativePathOverride, "Originals/missing-original.jpg")
        XCTAssertTrue(existingRequests.isEmpty)
    }

    func testGuidedRecoveryDoesNotStayBlankWhenTestMetadataIsCurrentAndRelaunches() async throws {
        let fixture = try makeFixture()
        _ = try fixture.deviceBStore.upsertSession(fixture.session)
        try saveMetadata(
            store: fixture.deviceBStore,
            property: fixture.property,
            session: fixture.session,
            orgID: fixture.orgID,
            shotID: fixture.shotID,
            issueID: fixture.issueID,
            guidedID: fixture.guidedID,
            shotUpdatedAt: Date(timeIntervalSinceReferenceDate: 130),
            issueLastSeenAt: Date(timeIntervalSinceReferenceDate: 130),
            guidedShotCapturedAt: Date(timeIntervalSinceReferenceDate: 120),
            note: "relaunch convergence",
            guidedTitle: "North overview",
            ordinaryGuided: true
        )
        var metadata = try fixture.deviceBStore.loadSessionMetadata(
            propertyID: fixture.property.id,
            sessionID: fixture.session.id
        )
        metadata.guidedShots = []
        try fixture.deviceBStore.saveSessionMetadataAtomically(
            propertyID: fixture.property.id,
            sessionID: fixture.session.id,
            metadata: metadata
        )
        let sessionFolder = fixture.deviceBStore.sessionFolderURL(
            propertyID: fixture.property.id,
            sessionID: fixture.session.id
        )

        let firstRefresh = GuidedCurrentSessionRecoveryUseCase().recover(
            from: metadata,
            session: fixture.session,
            sessionFolderURL: sessionFolder
        )
        let relaunchMetadata = try fixture.deviceBStore.loadSessionMetadata(
            propertyID: fixture.property.id,
            sessionID: fixture.session.id
        )
        let relaunchRefresh = GuidedCurrentSessionRecoveryUseCase().recover(
            from: relaunchMetadata,
            session: fixture.session,
            sessionFolderURL: sessionFolder
        )

        XCTAssertFalse(firstRefresh.isEmpty)
        XCTAssertEqual(relaunchRefresh.map(\.id), firstRefresh.map(\.id))
        XCTAssertEqual(relaunchRefresh.first?.shot?.imageLocalIdentifier, firstRefresh.first?.shot?.imageLocalIdentifier)
    }

    func testCompletedServerSnapshotRecoversGuidedPanelItemAndPhotoRequest() throws {
        let fixture = try makeFixture()
        _ = try fixture.deviceBStore.upsertSession(fixture.session)
        try saveMetadata(
            store: fixture.deviceBStore,
            property: fixture.property,
            session: fixture.session,
            orgID: fixture.orgID,
            shotID: fixture.shotID,
            issueID: fixture.issueID,
            guidedID: fixture.guidedID,
            shotUpdatedAt: Date(timeIntervalSinceReferenceDate: 130),
            issueLastSeenAt: Date(timeIntervalSinceReferenceDate: 130),
            guidedShotCapturedAt: Date(timeIntervalSinceReferenceDate: 120),
            note: "flagged shot",
            guidedTitle: "Flagged reference"
        )

        let guidedShotID = UUID()
        let remotePath = "orgs/test/sessions/\(fixture.session.id.uuidString)/guided.jpg"
        let ordinaryGuided = ShotMetadata(
            shotID: guidedShotID,
            propertyID: fixture.property.id,
            sessionID: fixture.session.id,
            createdAt: Date(timeIntervalSinceReferenceDate: 125),
            updatedAt: Date(timeIntervalSinceReferenceDate: 130),
            building: "A",
            elevation: "South",
            detailType: "Overview",
            angleIndex: 1,
            shotKey: "a-south-overview-1",
            isGuided: true,
            isFlagged: false,
            issueID: nil,
            issueStatus: nil,
            noteText: "guided shot",
            noteCategory: nil,
            originalFilename: "guided.jpg",
            originalRelativePath: remotePath,
            originalByteSize: 123,
            storageBucket: "media",
            storagePath: remotePath,
            stampedFilename: nil,
            stampedRelativePath: nil,
            captureMode: nil,
            lens: nil,
            exifOrientation: nil,
            latitude: nil,
            longitude: nil,
            accuracyMeters: nil,
            imageWidth: nil,
            imageHeight: nil
        )
        var metadata = try fixture.deviceBStore.loadSessionMetadata(
            propertyID: fixture.property.id,
            sessionID: fixture.session.id
        )
        metadata.guidedShots = []
        metadata.shots.append(ordinaryGuided)
        try fixture.deviceBStore.saveSessionMetadataAtomically(
            propertyID: fixture.property.id,
            sessionID: fixture.session.id,
            metadata: metadata
        )

        let rows = try fixture.deviceBStore.fetchGuidedShots(propertyID: fixture.property.id)
        XCTAssertEqual(rows.compactMap { $0.shot?.id }, [guidedShotID])
        XCTAssertEqual(rows.first?.isCompleted, true)
        XCTAssertEqual(rows.first?.shot?.imageLocalIdentifier,
                       fixture.deviceBStore.sessionFolderURL(
                        propertyID: fixture.property.id,
                        sessionID: fixture.session.id
                       ).appendingPathComponent(remotePath).path)

        let panel = fixture.appState.fastRuntimePreviewSideControlPayload(
            propertyID: fixture.property.id,
            sessionType: .fullDocumentation
        )
        XCTAssertEqual(panel.guidedShots.map(\.id), rows.map(\.id))
        let requests = fixture.appState.fastRuntimeGuidedPanelMediaHydrationRequests(
            propertyID: fixture.property.id,
            guidedShots: panel.guidedShots
        )
        XCTAssertEqual(requests.count, 1)
        XCTAssertEqual(requests.first?.sessionID, fixture.session.id)
        XCTAssertEqual(requests.first?.shotID, guidedShotID)
        XCTAssertEqual(try fixture.deviceBStore.fetchGuidedShots(propertyID: fixture.property.id).count, 1)

        var retired = rows[0]
        retired.status = .retired
        retired.isRetired = true
        try fixture.deviceBStore.saveGuidedShots([retired], propertyID: fixture.property.id)
        let afterRetirement = try fixture.deviceBStore.fetchGuidedShots(propertyID: fixture.property.id)
        XCTAssertEqual(afterRetirement.count, 1)
        XCTAssertTrue(afterRetirement[0].isRetired)
    }

    func testHistoricalRecoveryDoesNotReplaceNewerPhotoOnSameGuidedID() throws {
        let fixture = try makeFixture()
        _ = try fixture.deviceBStore.upsertSession(fixture.session)
        try saveMetadata(
            store: fixture.deviceBStore, property: fixture.property, session: fixture.session,
            orgID: fixture.orgID, shotID: fixture.shotID, issueID: fixture.issueID,
            guidedID: fixture.guidedID,
            shotUpdatedAt: Date(timeIntervalSinceReferenceDate: 130),
            issueLastSeenAt: Date(timeIntervalSinceReferenceDate: 130),
            guidedShotCapturedAt: Date(timeIntervalSinceReferenceDate: 120),
            note: "flagged shot", guidedTitle: "Flagged reference"
        )
        let olderID = UUID()
        let newerID = UUID()
        let remotePath = "orgs/test/older-downspout.jpg"
        let older = ShotMetadata(
            shotID: olderID, propertyID: fixture.property.id, sessionID: fixture.session.id,
            createdAt: Date(timeIntervalSinceReferenceDate: 125),
            updatedAt: Date(timeIntervalSinceReferenceDate: 130),
            building: "A", elevation: "West", detailType: "Downspout", angleIndex: 1,
            shotKey: "a|west|downspout|1", isGuided: true, isFlagged: false,
            issueID: nil, issueStatus: nil, noteText: nil, noteCategory: nil,
            originalFilename: "older-downspout.jpg", originalRelativePath: remotePath,
            originalByteSize: 123, storageBucket: "media", storagePath: remotePath,
            stampedFilename: nil, stampedRelativePath: nil, captureMode: nil,
            lens: nil, exifOrientation: nil, latitude: nil, longitude: nil,
            accuracyMeters: nil, imageWidth: nil, imageHeight: nil
        )
        var metadata = try fixture.deviceBStore.loadSessionMetadata(
            propertyID: fixture.property.id, sessionID: fixture.session.id
        )
        metadata.guidedShots = []
        metadata.shots.append(older)
        try fixture.deviceBStore.saveSessionMetadataAtomically(
            propertyID: fixture.property.id, sessionID: fixture.session.id, metadata: metadata
        )
        let current = GuidedShot(
            id: olderID, title: "A North Window", building: "A", targetElevation: "North",
            detailType: "Window", angleIndex: 1,
            shot: Shot(id: newerID, capturedAt: Date(timeIntervalSinceReferenceDate: 300)),
            isCompleted: true
        )
        try fixture.deviceBStore.saveGuidedShots([current], propertyID: fixture.property.id)

        let rows = try fixture.deviceBStore.fetchGuidedShots(propertyID: fixture.property.id)
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows[0].id, olderID)
        XCTAssertEqual(rows[0].detailType, "Window")
        XCTAssertEqual(rows[0].shot?.id, newerID)
    }

    func testCompletedSessionDoesNotReviveHistoricalPhotoOutsideItsGuidedChecklist() async throws {
        let fixture = try makeFixture()
        try seedDeviceBMetadata(
            fixture: fixture,
            shotUpdatedAt: Date(timeIntervalSinceReferenceDate: 130),
            issueLastSeenAt: Date(timeIntervalSinceReferenceDate: 130),
            guidedShotCapturedAt: Date(timeIntervalSinceReferenceDate: 120),
            note: "historical overview",
            guidedTitle: "A North Overview"
        )
        let orphanID = UUID()
        var metadata = try fixture.deviceBStore.loadSessionMetadata(
            propertyID: fixture.property.id, sessionID: fixture.session.id
        )
        let historicalShot = ShotMetadata(
            shotID: orphanID, propertyID: fixture.property.id, sessionID: fixture.session.id,
            createdAt: Date(timeIntervalSinceReferenceDate: 110),
            updatedAt: Date(timeIntervalSinceReferenceDate: 110),
            building: "A", elevation: "North", detailType: "Overview", angleIndex: 3,
            shotKey: ShotMetadata.makeShotKey(
                building: "A", elevation: "North", detailType: "Overview", angleIndex: 3
            ),
            isGuided: true, isFlagged: false, issueID: nil, issueStatus: nil,
            noteText: nil, noteCategory: nil, originalFilename: "orphan.jpg",
            originalRelativePath: "Originals/orphan.jpg", originalByteSize: 123,
            storageBucket: "media", storagePath: "orgs/test/orphan.jpg",
            stampedFilename: nil, stampedRelativePath: nil, captureMode: nil,
            lens: nil, exifOrientation: nil, latitude: nil, longitude: nil,
            accuracyMeters: nil, imageWidth: nil, imageHeight: nil
        )
        metadata.shots.append(historicalShot)
        try fixture.deviceBStore.saveSessionMetadataAtomically(
            propertyID: fixture.property.id, sessionID: fixture.session.id, metadata: metadata
        )

        let authoritative = try XCTUnwrap(metadata.guidedShots.first)
        let orphan = GuidedShot(
            id: orphanID, title: "A North Overview", building: "A",
            targetElevation: "North", detailType: "Overview", angleIndex: 3,
            shot: Shot(id: orphanID, capturedAt: historicalShot.createdAt), isCompleted: true
        )
        try fixture.deviceBStore.saveGuidedShots(
            [authoritative, orphan], propertyID: fixture.property.id
        )
        XCTAssertEqual(
            try fixture.deviceBStore.fetchGuidedShots(propertyID: fixture.property.id).map(\.id),
            [authoritative.id]
        )

        let remoteData = Data("""
            [{"id":"\(orphanID.uuidString)","org_id":"\(fixture.orgID.uuidString)",
              "property_id":"\(fixture.property.id.uuidString)",
              "session_id":"\(fixture.session.id.uuidString)",
              "created_at":"2026-09-25T12:00:00Z",
              "building":"A","elevation":"North","detail_type":"Overview",
              "angle_index":3,"is_guided":true,"is_flagged":false,
              "storage_bucket":"media","storage_path":"orgs/test/orphan.jpg"}]
            """.utf8)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let remote = try decoder.decode([RemoteShotMetadataRecord].self, from: remoteData)
        let mergedCount = await fixture.appState.mergeRemoteOrdinaryGuidedReferences(
            remote, propertyID: fixture.property.id, activeOrganizationID: fixture.orgID
        )
        XCTAssertEqual(mergedCount, 0)
        XCTAssertEqual(
            try fixture.deviceBStore.fetchGuidedShots(propertyID: fixture.property.id).map(\.id),
            [authoritative.id]
        )
    }

    func testHistoricalRemoteGuidedPhotoDoesNotFillRetiredChecklistSlot() async throws {
        let fixture = try makeFixture()
        let active = GuidedShot(
            title: "A North Roofline", building: "A", targetElevation: "North",
            detailType: "Roofline", angleIndex: 1
        )
        let retired = GuidedShot(
            status: .retired, title: "A North Sidewalk", building: "A",
            targetElevation: "North", detailType: "Sidewalk", angleIndex: 1,
            isRetired: true
        )
        try fixture.deviceBStore.saveGuidedShots(
            [active, retired], propertyID: fixture.property.id
        )
        let historicalID = UUID()
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let remote = try decoder.decode([RemoteShotMetadataRecord].self, from: Data(
            """
            [{"id":"\(historicalID.uuidString)","org_id":"\(fixture.orgID.uuidString)",
              "property_id":"\(fixture.property.id.uuidString)",
              "session_id":"\(fixture.session.id.uuidString)",
              "created_at":"2026-09-29T14:36:03Z",
              "building":"A","elevation":"North","detail_type":"Overview",
              "angle_index":3,"is_guided":true,"is_flagged":false,
              "storage_bucket":"media","storage_path":"orgs/test/old-overview.jpg"}]
            """.utf8
        ))

        let mergedCount = await fixture.appState.mergeRemoteOrdinaryGuidedReferences(
            remote, propertyID: fixture.property.id, activeOrganizationID: fixture.orgID
        )
        XCTAssertEqual(mergedCount, 0)
        XCTAssertEqual(
            try fixture.deviceBStore.fetchGuidedShots(propertyID: fixture.property.id).map(\.id),
            [active.id, retired.id]
        )
    }

    func testExistingGuidedChecklistReceivesRemoteRetireReclassifyAndRestore() async throws {
        let fixture = try makeFixture()
        let first = GuidedShot(
            id: fixture.guidedID, title: "A North Overview", building: "A",
            targetElevation: "North", detailType: "Overview", angleIndex: 1,
            shot: Shot(id: fixture.shotID, capturedAt: Date(timeIntervalSince1970: 1_000)),
            isCompleted: true
        )
        let other = GuidedShot(
            title: "A South Overview", building: "A", targetElevation: "South",
            detailType: "Overview", angleIndex: 1
        )
        try fixture.deviceBStore.saveGuidedShots([first, other], propertyID: fixture.property.id)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        func remote(_ lifecycle: String, updatedAt: String) throws -> [RemoteShotMetadataRecord] {
            try decoder.decode([RemoteShotMetadataRecord].self, from: Data("""
                [{"id":"\(fixture.shotID.uuidString)","org_id":"\(fixture.orgID.uuidString)",
                  "property_id":"\(fixture.property.id.uuidString)",
                  "session_id":"\(fixture.session.id.uuidString)",
                  "updated_at":"\(updatedAt)","lifecycle_updated_at":"\(updatedAt)",
                  "lifecycle_state":"\(lifecycle)","building":"B","elevation":"East",
                  "detail_type":"Roofline","angle_index":2,"is_guided":true}]
                """.utf8))
        }

        let retiredMergeCount = await fixture.appState.mergeRemoteOrdinaryGuidedReferences(
            try remote("retired", updatedAt: "2026-11-20T12:00:00Z"),
            propertyID: fixture.property.id, activeOrganizationID: fixture.orgID
        )
        XCTAssertEqual(retiredMergeCount, 1)
        var rows = try fixture.deviceBStore.fetchGuidedShots(propertyID: fixture.property.id)
        XCTAssertEqual(rows.count, 2)
        XCTAssertEqual(rows[0].status, .retired)
        XCTAssertEqual(rows[0].building, "B")
        XCTAssertEqual(rows[0].targetElevation, "East")
        XCTAssertEqual(rows[0].detailType, "Roofline")
        XCTAssertEqual(rows[0].angleIndex, 2)
        XCTAssertEqual(rows[1].id, other.id)
        let restoredMergeCount = await fixture.appState.mergeRemoteOrdinaryGuidedReferences(
            try remote("active", updatedAt: "2026-11-20T13:00:00Z"),
            propertyID: fixture.property.id, activeOrganizationID: fixture.orgID
        )
        XCTAssertEqual(restoredMergeCount, 1)
        rows = try fixture.deviceBStore.fetchGuidedShots(propertyID: fixture.property.id)
        XCTAssertEqual(rows[0].status, .active)
        XCTAssertFalse(rows[0].isRetired)
    }

    func testUnchangedRemoteGuidedClassificationDoesNotRewriteLocalRow() async throws {
        let fixture = try makeFixture()
        let classifiedAt = try XCTUnwrap(
            ISO8601DateFormatter().date(from: "2026-11-20T12:30:42Z")
        )
        let guided = GuidedShot(
            id: fixture.guidedID,
            title: "B1 North Overview",
            building: "B1",
            targetElevation: "North",
            detailType: "Overview",
            angleIndex: 1,
            shot: Shot(id: fixture.shotID, capturedAt: classifiedAt),
            isCompleted: true,
            reassignedAt: classifiedAt
        )
        try fixture.deviceBStore.saveGuidedShots([guided], propertyID: fixture.property.id)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let remote = try decoder.decode([RemoteShotMetadataRecord].self, from: Data("""
            [{"id":"\(fixture.shotID.uuidString)","org_id":"\(fixture.orgID.uuidString)",
              "property_id":"\(fixture.property.id.uuidString)",
              "session_id":"\(fixture.session.id.uuidString)",
              "updated_at":"2026-11-20T12:30:43Z",
              "building":"B1","elevation":"North","detail_type":"Overview",
              "angle_index":1,"is_guided":true}]
            """.utf8))

        for _ in 0..<2 {
            let changed = await fixture.appState.mergeRemoteOrdinaryGuidedReferences(
                remote, propertyID: fixture.property.id, activeOrganizationID: fixture.orgID
            )
            XCTAssertEqual(changed, 0)
        }
        XCTAssertEqual(
            try fixture.deviceBStore.fetchGuidedShotsForFastCapture(propertyID: fixture.property.id),
            [guided]
        )
    }

    func testGuidedReclassificationOnLaterPhotoUpdatesEarlierCheckpoint() async throws {
        let fixture = try makeFixture()
        let laterShotID = UUID()
        let earlier = GuidedShot(
            id: fixture.guidedID, title: "A North Entry / Porch", building: "A",
            targetElevation: "North", detailType: "Entry / Porch", angleIndex: 2,
            shot: Shot(id: fixture.shotID, capturedAt: Date(timeIntervalSince1970: 1_000)),
            isCompleted: true
        )
        try fixture.deviceBStore.saveGuidedShots([earlier], propertyID: fixture.property.id)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let remote = try decoder.decode([RemoteShotMetadataRecord].self, from: Data("""
            [
              {"id":"\(fixture.shotID.uuidString)","org_id":"\(fixture.orgID.uuidString)",
               "property_id":"\(fixture.property.id.uuidString)","session_id":"\(fixture.session.id.uuidString)",
               "created_at":"2026-11-18T10:00:00Z","updated_at":"2026-11-18T10:00:00Z",
               "building":"A","elevation":"North","detail_type":"Entry / Porch","angle_index":2,
               "shot_key":"a|north|entry / porch|2","is_guided":true},
              {"id":"\(laterShotID.uuidString)","org_id":"\(fixture.orgID.uuidString)",
               "property_id":"\(fixture.property.id.uuidString)","session_id":"\(fixture.session.id.uuidString)",
               "created_at":"2026-11-19T10:00:00Z","updated_at":"2026-11-20T13:00:00Z",
               "building":"A","elevation":"North","detail_type":"Overview","angle_index":1,
               "shot_key":"a|north|overview|1",
               "logical_shot_identity":"\(fixture.session.id.uuidString.lowercased())|flagged|no-issue|a|north|entry / porch|2",
               "is_guided":true}
            ]
            """.utf8))

        let mergedCount = await fixture.appState.mergeRemoteOrdinaryGuidedReferences(
            remote, propertyID: fixture.property.id, activeOrganizationID: fixture.orgID
        )
        XCTAssertEqual(mergedCount, 1)
        let rows = try fixture.deviceBStore.fetchGuidedShots(propertyID: fixture.property.id)
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows[0].shot?.id, fixture.shotID)
        XCTAssertEqual(rows[0].detailType, "Overview")
        XCTAssertEqual(rows[0].angleIndex, 1)
    }

    func testReclassifiedReplacementDoesNotResurrectOlderGuidedCard() async throws {
        let fixture = try makeFixture()
        let oldPoolID = UUID()
        let replacementID = UUID()
        let entry = GuidedShot(
            title: "A North Entry / Porch", building: "A", targetElevation: "North",
            detailType: "Entry / Porch", angleIndex: 1,
            shot: Shot(id: fixture.shotID, capturedAt: Date(timeIntervalSince1970: 1_000)),
            isCompleted: true
        )
        let oldPool = GuidedShot(
            id: oldPoolID, title: "A East Pool / Outdoor Amenities", building: "A",
            targetElevation: "East", detailType: "Pool / Outdoor Amenities", angleIndex: 1,
            shot: Shot(id: oldPoolID, capturedAt: Date(timeIntervalSince1970: 2_000)),
            isCompleted: true
        )
        let replacement = GuidedShot(
            id: replacementID, title: "A North Window", building: "A",
            targetElevation: "North", detailType: "Window", angleIndex: 1,
            shot: Shot(id: replacementID, capturedAt: Date(timeIntervalSince1970: 3_000)),
            isCompleted: true
        )
        try fixture.deviceBStore.saveGuidedShots(
            [entry, oldPool, replacement], propertyID: fixture.property.id
        )

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let remote = try decoder.decode([RemoteShotMetadataRecord].self, from: Data("""
            [
              {"id":"\(fixture.shotID.uuidString)","org_id":"\(fixture.orgID.uuidString)",
               "property_id":"\(fixture.property.id.uuidString)","session_id":"\(fixture.session.id.uuidString)",
               "created_at":"2026-11-18T10:00:00Z","updated_at":"2026-11-18T10:00:00Z",
               "building":"A","elevation":"North","detail_type":"Entry / Porch","angle_index":1,
               "shot_key":"a|north|entry / porch|1","is_guided":true},
              {"id":"\(oldPoolID.uuidString)","org_id":"\(fixture.orgID.uuidString)",
               "property_id":"\(fixture.property.id.uuidString)","session_id":"\(fixture.session.id.uuidString)",
               "created_at":"2026-11-19T10:00:00Z","updated_at":"2026-11-19T10:00:00Z",
               "building":"A","elevation":"East","detail_type":"Pool / Outdoor Amenities","angle_index":1,
               "shot_key":"a|east|pool / outdoor amenities|1",
               "logical_shot_identity":"\(fixture.session.id.uuidString.lowercased())|flagged|no-issue|a|north|overview|2",
               "is_guided":true,"upload_state":"uploaded","storage_bucket":"media",
               "storage_path":"orgs/test/old-pool.jpg"},
              {"id":"\(replacementID.uuidString)","org_id":"\(fixture.orgID.uuidString)",
               "property_id":"\(fixture.property.id.uuidString)","session_id":"\(fixture.session.id.uuidString)",
               "created_at":"2026-11-20T10:00:00Z","updated_at":"2026-11-21T10:00:00Z",
               "building":"A","elevation":"North","detail_type":"Window","angle_index":1,
               "shot_key":"a|north|window|1",
               "logical_shot_identity":"\(fixture.session.id.uuidString.lowercased())|flagged|no-issue|a|east|pool / outdoor amenities|1",
               "is_guided":true,"upload_state":"uploaded","storage_bucket":"media",
               "storage_path":"orgs/test/new-window.jpg"}
            ]
            """.utf8))

        let mergedCount = await fixture.appState.mergeRemoteOrdinaryGuidedReferences(
            remote, propertyID: fixture.property.id, activeOrganizationID: fixture.orgID
        )
        XCTAssertGreaterThan(mergedCount, 0)
        let rows = try fixture.deviceBStore.fetchGuidedShots(propertyID: fixture.property.id)
        XCTAssertEqual(rows.count, 2)
        XCTAssertEqual(rows.filter { $0.detailType == "Window" }.count, 1)
        XCTAssertFalse(rows.contains { $0.detailType == "Pool / Outdoor Amenities" })
        XCTAssertEqual(rows.first { $0.detailType == "Window" }?.shot?.id, replacementID)
        XCTAssertEqual(rows.first { $0.detailType == "Entry / Porch" }?.shot?.id, fixture.shotID)
    }

    func testSupersedesIdentityCollapsesGuidedCardsAcrossDifferentLabels() async throws {
        let fixture = try makeFixture()
        let oldID = UUID()
        let newID = UUID()
        let old = GuidedShot(
            id: oldID, title: "A South Roofline", building: "A", targetElevation: "South",
            detailType: "Roofline", angleIndex: 1,
            shot: Shot(id: oldID, capturedAt: Date(timeIntervalSince1970: 2_000)),
            isCompleted: true
        )
        let current = GuidedShot(
            id: newID, title: "A East Elevation", building: "A", targetElevation: "East",
            detailType: "Elevation", angleIndex: 1,
            shot: Shot(id: newID, capturedAt: Date(timeIntervalSince1970: 3_000)),
            isCompleted: true
        )
        try fixture.deviceBStore.saveGuidedShots([old, current], propertyID: fixture.property.id)

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let remote = try decoder.decode([RemoteShotMetadataRecord].self, from: Data("""
            [
              {"id":"\(oldID.uuidString)","org_id":"\(fixture.orgID.uuidString)",
               "property_id":"\(fixture.property.id.uuidString)","session_id":"\(fixture.session.id.uuidString)",
               "created_at":"2026-11-22T20:00:00Z","updated_at":"2026-11-22T20:00:00Z",
               "building":"A","elevation":"South","detail_type":"Roofline","angle_index":1,
               "shot_key":"a|south|roofline|1","is_guided":true,"upload_state":"uploaded",
               "storage_bucket":"media","storage_path":"orgs/test/old.jpg"},
              {"id":"\(newID.uuidString)","org_id":"\(fixture.orgID.uuidString)",
               "property_id":"\(fixture.property.id.uuidString)","session_id":"\(fixture.session.id.uuidString)",
               "created_at":"2026-11-22T21:00:00Z","updated_at":"2026-11-22T21:00:00Z",
               "building":"A","elevation":"East","detail_type":"Elevation","angle_index":1,
               "shot_key":"a|east|elevation|1","supersedes_shot_id":"\(oldID.uuidString)",
               "is_guided":true,"upload_state":"uploaded","storage_bucket":"media",
               "storage_path":"orgs/test/new.jpg"}
            ]
            """.utf8))

        let mergedCount = await fixture.appState.mergeRemoteOrdinaryGuidedReferences(
            remote, propertyID: fixture.property.id, activeOrganizationID: fixture.orgID
        )
        XCTAssertGreaterThan(mergedCount, 0)
        let rows = try fixture.deviceBStore.fetchGuidedShots(propertyID: fixture.property.id)
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows[0].shot?.id, newID)
        XCTAssertEqual(rows[0].targetElevation, "East")
        XCTAssertEqual(rows[0].detailType, "Elevation")
    }

    func testFastRuntimeGuidedReplacementKeepsPhotoLineageThroughNormalization() {
        let oldShotID = UUID()
        let context = AppState.FastRuntimeCaptureMetadataContext(
            building: "A", elevation: "East", detailType: "Elevation", angleIndex: 1,
            isGuided: true, isFlagged: false, captureIntentSource: "guided",
            supersedesShotID: oldShotID
        )
        let normalized = AppState.normalizedFastRuntimeMetadataContext(context)
        XCTAssertEqual(normalized.supersedesShotID, oldShotID)
        XCTAssertEqual(normalized.withAngleIndex(2).supersedesShotID, oldShotID)
        XCTAssertEqual(normalized.reclassified(
            building: "A", elevation: "South", detailType: "Roofline", angleIndex: 1
        ).supersedesShotID, oldShotID)
    }

    func testCurrentGuidedLineageExcludesLegacyOrphanRetake() throws {
        let baselineID = UUID()
        let entryID = UUID()
        let foundationID = UUID()
        let oldRetakeID = UUID()
        let oldReplacementID = UUID()
        let latestID = UUID()
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let rows = try decoder.decode([RemoteShotMetadataRecord].self, from: Data("""
            [
              {"id":"\(entryID)","session_id":"\(baselineID)","created_at":"2026-11-20T10:00:00Z",
               "shot_key":"b1|north|entry / porch|1","capture_kind":"captured","is_guided":true},
              {"id":"\(foundationID)","session_id":"\(baselineID)","created_at":"2026-11-20T10:01:00Z",
               "shot_key":"b1|south|foundation|1","capture_kind":"captured","is_guided":true},
              {"id":"\(oldRetakeID)","created_at":"2026-11-21T10:00:00Z",
               "shot_key":"b1|south|roofline|1","capture_kind":"retake","is_guided":true},
              {"id":"\(oldReplacementID)","created_at":"2026-11-22T10:00:00Z",
               "shot_key":"b1|east|elevation|1","capture_kind":"retake","is_guided":true,
               "supersedes_shot_id":"\(oldRetakeID)"},
              {"id":"\(latestID)","created_at":"2026-11-23T10:00:00Z",
               "shot_key":"b1|west|sidewalk|2","capture_kind":"captured","is_guided":true,
               "supersedes_shot_id":"\(foundationID)"}
            ]
            """.utf8))
        let eligible = AppState.currentGuidedRemoteShotIDs(
            rows, baselineSessionID: baselineID,
            baselineShotIDs: [entryID, foundationID],
            baselineShotKeys: ["b1|north|entry / porch|1", "b1|south|foundation|1"],
            baselineStartedAt: try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-11-20T10:00:00Z"))
        )
        XCTAssertTrue(eligible.contains(latestID))
        XCTAssertFalse(eligible.contains(oldRetakeID))
        XCTAssertFalse(eligible.contains(oldReplacementID))
    }

    func testCanonicalRemoteGuidedSlotsUseLargestSourceVisitAndExcludeLaterNewWork() throws {
        let baselineID = UUID()
        let followUpID = UUID()
        let entryID = UUID()
        let foundationID = UUID()
        let replacementID = UUID()
        let unrelatedID = UUID()
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let rows = try decoder.decode([RemoteShotMetadataRecord].self, from: Data("""
        [
          {"id":"\(entryID)","session_id":"\(baselineID)","created_at":"2026-11-20T10:00:00Z",
           "shot_key":"b1|north|entry / porch|1","is_guided":true},
          {"id":"\(foundationID)","session_id":"\(baselineID)","created_at":"2026-11-20T10:01:00Z",
           "shot_key":"b1|south|foundation|1","is_guided":true},
          {"id":"\(replacementID)","session_id":"\(followUpID)","created_at":"2026-11-21T10:00:00Z",
           "shot_key":"b1|west|sidewalk|1","logical_shot_identity":"visit|normal|b1|south|foundation|1",
           "supersedes_shot_id":"\(foundationID)","is_guided":true},
          {"id":"\(unrelatedID)","session_id":"\(followUpID)","created_at":"2026-11-21T10:01:00Z",
           "shot_key":"b1|east|roofline|1","is_guided":true}
        ]
        """.utf8))
        let selected = try XCTUnwrap(AppState.canonicalGuidedRemoteShotIDs(
            rows, preferredBaselineSessionID: nil
        ))
        XCTAssertEqual(selected, [entryID, foundationID, replacementID])
        XCTAssertFalse(selected.contains(unrelatedID))
    }

    func testCompletedFollowUpRestoresUploadedAngleMissingFromSavedChecklist() async throws {
        let fixture = try makeFixture()
        let baseline = try fixture.deviceBStore.upsertSession(fixture.session)
        var property = fixture.property
        property.baselineSessionID = baseline.id
        _ = try fixture.deviceBStore.updateProperty(property)
        let followUp = try fixture.deviceBStore.upsertSession(Session(
            propertyID: property.id, fullDocumentationMode: .followUp,
            startedAt: Date(timeIntervalSinceReferenceDate: 300),
            status: .completed, isSealed: true
        ))
        let firstID = UUID()
        let missingID = UUID()
        let thirdID = UUID()
        let capturedAt = Date(timeIntervalSinceReferenceDate: 320)
        let first = GuidedShot(
            id: firstID, title: "B1 South Overview", building: "B1",
            targetElevation: "South", detailType: "Overview", angleIndex: 1,
            shot: Shot(id: firstID, capturedAt: capturedAt), isCompleted: true
        )
        let third = GuidedShot(
            id: thirdID, title: "B1 North Overview", building: "B1",
            targetElevation: "North", detailType: "Overview", angleIndex: 2,
            shot: Shot(id: thirdID, capturedAt: capturedAt), isCompleted: true
        )
        try fixture.deviceBStore.saveGuidedShots([first, third], propertyID: property.id)
        func shot(_ id: UUID, angle: Int) -> ShotMetadata {
            ShotMetadata(
                shotID: id, propertyID: property.id, sessionID: followUp.id,
                createdAt: capturedAt, updatedAt: capturedAt,
                building: "B1", elevation: "North", detailType: "Overview", angleIndex: angle,
                shotKey: "b1|north|overview|\(angle)", isGuided: true, isFlagged: false,
                issueID: nil, issueStatus: nil, noteText: nil, noteCategory: nil,
                originalFilename: "\(id.uuidString).jpg",
                originalRelativePath: "Originals/\(id.uuidString).jpg",
                originalByteSize: 100, storageBucket: "media",
                storagePath: "sessions/\(followUp.id)/shots/\(id)/\(id).jpg",
                stampedFilename: nil, stampedRelativePath: nil, captureMode: nil,
                lens: nil, exifOrientation: nil, latitude: nil, longitude: nil,
                accuracyMeters: nil, imageWidth: nil, imageHeight: nil
            )
        }
        var metadata = try fixture.deviceBStore.loadSessionMetadata(
            propertyID: property.id, sessionID: followUp.id
        )
        metadata.shots = [shot(missingID, angle: 1), shot(thirdID, angle: 2)]
        metadata.guidedShots = [third]
        try fixture.deviceBStore.saveSessionMetadataAtomically(
            propertyID: property.id, sessionID: followUp.id, metadata: metadata
        )
        fixture.appState._debugRefreshPropertiesLocallyForTests()
        XCTAssertEqual(
            fixture.appState.sessions(for: property.id).first(where: { $0.id == followUp.id })?.fullDocumentationMode,
            .followUp,
            "completed Follow-Up must be classified before cloud merge"
        )
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let remote = try decoder.decode([RemoteShotMetadataRecord].self, from: Data("""
        [
          {"id":"\(firstID)","org_id":"\(fixture.orgID)","property_id":"\(property.id)",
           "session_id":"\(baseline.id)","created_at":"2026-12-04T18:45:00Z",
           "building":"B1","elevation":"South","detail_type":"Overview","angle_index":1,
           "shot_key":"b1|south|overview|1","is_guided":true,"upload_state":"uploaded"},
          {"id":"\(missingID)","org_id":"\(fixture.orgID)","property_id":"\(property.id)",
           "session_id":"\(followUp.id)","created_at":"2026-12-04T18:56:00Z",
           "building":"B1","elevation":"North","detail_type":"Overview","angle_index":1,
           "shot_key":"b1|north|overview|1","is_guided":true,"upload_state":"uploaded"},
          {"id":"\(thirdID)","org_id":"\(fixture.orgID)","property_id":"\(property.id)",
           "session_id":"\(followUp.id)","created_at":"2026-12-04T19:40:00Z",
           "building":"B1","elevation":"North","detail_type":"Overview","angle_index":2,
           "shot_key":"b1|north|overview|2","is_guided":true,"upload_state":"uploaded"}
        ]
        """.utf8))
        let completedIDs = Set(fixture.appState.sessions(for: property.id).compactMap { session -> UUID? in
            guard session.status == .completed, session.isSealed,
                  session.sessionType == .fullDocumentation,
                  session.fullDocumentationMode == .followUp else { return nil }
            return session.id
        })
        XCTAssertTrue(completedIDs.contains(followUp.id), "completed Follow-Up should be eligible")
        let selected = try XCTUnwrap(AppState.canonicalGuidedRemoteShotIDs(
            remote, preferredBaselineSessionID: baseline.id,
            completedFollowUpSessionIDs: completedIDs
        ))
        XCTAssertTrue(selected.contains(missingID), "cloud selection should include omitted angle")
        let mergedCount = await fixture.appState.mergeRemoteOrdinaryGuidedReferences(
            remote, propertyID: property.id, activeOrganizationID: fixture.orgID,
            completedServerSessionIDs: [baseline.id, followUp.id]
        )
        XCTAssertGreaterThan(mergedCount, 0)
        let restored = try fixture.deviceBStore.fetchGuidedShots(propertyID: property.id)
        let restoredIDs = Set(restored.compactMap { $0.shot?.id })
        XCTAssertTrue(restoredIDs.contains(firstID), "baseline photo should remain")
        XCTAssertTrue(restoredIDs.contains(missingID), "omitted Follow-Up angle should return")
        XCTAssertTrue(restoredIDs.contains(thirdID), "existing Follow-Up angle should remain")
    }

    func testCompletedFollowUpAddsNewGuidedSlotsWithoutIncludingOtherVisits() throws {
        let baselineID = UUID()
        let completedFollowUpID = UUID()
        let otherSessionID = UUID()
        let draftID = UUID()
        let originalID = UUID()
        let secondID = UUID()
        let thirdID = UUID()
        let unrelatedID = UUID()
        let draftShotID = UUID()
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let rows = try decoder.decode([RemoteShotMetadataRecord].self, from: Data("""
        [
          {"id":"\(originalID)","session_id":"\(baselineID)","created_at":"2026-12-04T18:45:00Z",
           "shot_key":"b1|south|overview|1","is_guided":true},
          {"id":"\(secondID)","session_id":"\(completedFollowUpID)","created_at":"2026-12-04T19:00:00Z",
           "shot_key":"b1|north|overview|1","is_guided":true},
          {"id":"\(thirdID)","session_id":"\(completedFollowUpID)","created_at":"2026-12-04T19:40:00Z",
           "shot_key":"b1|north|overview|2","is_guided":true},
          {"id":"\(unrelatedID)","session_id":"\(otherSessionID)","created_at":"2026-12-04T20:00:00Z",
           "shot_key":"b1|east|roofline|1","is_guided":true},
          {"id":"\(draftShotID)","session_id":"\(draftID)","created_at":"2026-12-04T21:00:00Z",
           "shot_key":"b1|north|overview|3","is_guided":true}
        ]
        """.utf8))

        let selected = try XCTUnwrap(AppState.canonicalGuidedRemoteShotIDs(
            rows,
            preferredBaselineSessionID: baselineID,
            completedFollowUpSessionIDs: [completedFollowUpID]
        ))
        XCTAssertEqual(selected, [originalID, secondID, thirdID])
        XCTAssertFalse(selected.contains(unrelatedID))
        XCTAssertFalse(selected.contains(draftShotID))
    }

    func testCanonicalRemoteGuidedSlotsPreserveOriginalAcrossReclassifications() throws {
        let baselineID = UUID()
        let followUpID = UUID()
        let originalID = UUID()
        let replacementID = UUID()
        let latestID = UUID()
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let rows = try decoder.decode([RemoteShotMetadataRecord].self, from: Data("""
        [
          {"id":"\(originalID)","session_id":"\(baselineID)","created_at":"2026-11-20T10:00:00Z",
           "shot_key":"b1|north|entry / porch|1","is_guided":true},
          {"id":"\(replacementID)","session_id":"\(followUpID)","created_at":"2026-11-21T10:00:00Z",
           "shot_key":"b1|east|pool / outdoor amenities|1",
           "logical_shot_identity":"visit|normal|b1|north|entry / porch|1","is_guided":true},
          {"id":"\(latestID)","session_id":"\(followUpID)","created_at":"2026-11-22T10:00:00Z",
           "shot_key":"b1|north|window|1",
           "logical_shot_identity":"visit|normal|b1|east|pool / outdoor amenities|1","is_guided":true}
        ]
        """.utf8))
        let selected = try XCTUnwrap(AppState.canonicalGuidedRemoteShotIDs(
            rows, preferredBaselineSessionID: baselineID
        ))
        XCTAssertEqual(selected, [originalID, replacementID, latestID])
    }

    func testCanonicalCloudLineagePrunesCapturedLocalRowOutsideSourceVisit() async throws {
        let fixture = try makeFixture()
        let laterSessionID = UUID()
        let entryID = UUID()
        let sidewalkID = UUID()
        let extraID = UUID()
        let capturedAt = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-11-20T10:00:00Z"))
        let entry = GuidedShot(
            id: entryID, title: "A North Entry / Porch", building: "A",
            targetElevation: "North", detailType: "Entry / Porch", angleIndex: 1,
            shot: Shot(id: entryID, capturedAt: capturedAt), isCompleted: true
        )
        let sidewalk = GuidedShot(
            id: sidewalkID, title: "A West Sidewalk", building: "A",
            targetElevation: "West", detailType: "Sidewalk", angleIndex: 1,
            shot: Shot(id: sidewalkID, capturedAt: capturedAt), isCompleted: true
        )
        let extra = GuidedShot(
            id: extraID, title: "A East Elevation", building: "A",
            targetElevation: "East", detailType: "Elevation", angleIndex: 1,
            shot: Shot(id: extraID, capturedAt: capturedAt), isCompleted: true
        )
        try fixture.deviceBStore.saveGuidedShots(
            [entry, sidewalk, extra], propertyID: fixture.property.id
        )
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let rows = try decoder.decode([RemoteShotMetadataRecord].self, from: Data("""
        [
          {"id":"\(entryID)","org_id":"\(fixture.orgID)","property_id":"\(fixture.property.id)",
           "session_id":"\(fixture.session.id)","created_at":"2026-11-20T10:00:00Z",
           "shot_key":"a|north|entry / porch|1","is_guided":true},
          {"id":"\(sidewalkID)","org_id":"\(fixture.orgID)","property_id":"\(fixture.property.id)",
           "session_id":"\(fixture.session.id)","created_at":"2026-11-20T10:01:00Z",
           "shot_key":"a|west|sidewalk|1","is_guided":true},
          {"id":"\(extraID)","org_id":"\(fixture.orgID)","property_id":"\(fixture.property.id)",
           "session_id":"\(laterSessionID)","created_at":"2026-11-21T10:00:00Z",
           "shot_key":"a|east|elevation|1","is_guided":true}
        ]
        """.utf8))

        _ = await fixture.appState.mergeRemoteOrdinaryGuidedReferences(
            rows, propertyID: fixture.property.id, activeOrganizationID: fixture.orgID
        )
        let remaining = try fixture.deviceBStore.fetchGuidedShots(propertyID: fixture.property.id)
        XCTAssertEqual(Set(remaining.map(\.id)), [entryID, sidewalkID])
    }

    func testCurrentBaselineRestoresMissingEntryAfterOrphanPrune() async throws {
        let fixture = try makeFixture()
        let capturedAt = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-11-22T21:30:00Z"))
        var baselineSession = fixture.session
        baselineSession.startedAt = capturedAt.addingTimeInterval(-60)
        let baseline = try fixture.deviceBStore.upsertSession(baselineSession)
        let entryID = UUID()
        let foundationID = UUID()
        let copiedOldID = UUID()
        let olderSessionID = UUID()
        let oldSidewalkID = UUID()
        let sidewalkID = UUID()
        let orphanID = UUID()
        let followID = UUID()
        func baselineShot(_ id: UUID, elevation: String, detail: String) -> ShotMetadata {
            ShotMetadata(
                shotID: id, propertyID: fixture.property.id, sessionID: baseline.id,
                createdAt: capturedAt, updatedAt: capturedAt,
                building: "B1", elevation: elevation, detailType: detail, angleIndex: 1,
                shotKey: "b1|\(elevation.lowercased())|\(detail.lowercased())|1",
                isGuided: true, isFlagged: false, issueID: nil, issueStatus: nil,
                noteText: nil, noteCategory: nil, originalFilename: "baseline.jpg",
                originalRelativePath: "Originals/baseline.jpg", originalByteSize: 123,
                storageBucket: "media", storagePath: "orgs/test/baseline.jpg",
                stampedFilename: nil, stampedRelativePath: nil, captureMode: nil,
                lens: nil, exifOrientation: nil, latitude: nil, longitude: nil,
                accuracyMeters: nil, imageWidth: nil, imageHeight: nil
            )
        }
        var metadata = try fixture.deviceBStore.loadSessionMetadata(
            propertyID: fixture.property.id, sessionID: baseline.id
        )
        metadata.startedAt = baseline.startedAt
        metadata.shots = [
            baselineShot(entryID, elevation: "North", detail: "Entry / Porch"),
            baselineShot(foundationID, elevation: "South", detail: "Foundation"),
            baselineShot(copiedOldID, elevation: "East", detail: "Elevation")
        ]
        try fixture.deviceBStore.saveSessionMetadataAtomically(
            propertyID: fixture.property.id, sessionID: baseline.id, metadata: metadata
        )
        let crossWired = GuidedShot(
            id: oldSidewalkID, title: "B1 East Elevation", building: "B1",
            targetElevation: "East", detailType: "Elevation", angleIndex: 1,
            shot: Shot(id: orphanID, capturedAt: capturedAt), isCompleted: true
        )
        let sidewalk = GuidedShot(
            id: sidewalkID, title: "B1 West Sidewalk", building: "B1",
            targetElevation: "West", detailType: "Sidewalk", angleIndex: 2,
            shot: Shot(id: sidewalkID, capturedAt: capturedAt.addingTimeInterval(60)),
            isCompleted: true
        )
        try fixture.deviceBStore.saveGuidedShots(
            [crossWired, sidewalk], propertyID: fixture.property.id
        )
        fixture.appState._debugRefreshPropertiesLocallyForTests()
        XCTAssertEqual(fixture.appState.sessions(for: fixture.property.id).map(\.id), [baseline.id])
        XCTAssertEqual(try fixture.deviceBStore.loadSessionMetadata(
            propertyID: fixture.property.id, sessionID: baseline.id
        ).shots.count, 3)

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let remote = try decoder.decode([RemoteShotMetadataRecord].self, from: Data("""
            [
              {"id":"\(entryID)","org_id":"\(fixture.orgID)","property_id":"\(fixture.property.id)",
               "session_id":"\(baseline.id)","created_at":"2026-11-22T21:30:00Z",
               "building":"B1","elevation":"North","detail_type":"Entry / Porch","angle_index":1,
               "shot_key":"b1|north|entry / porch|1","capture_kind":"captured","is_guided":true,
               "upload_state":"uploaded","storage_bucket":"media","storage_path":"orgs/test/entry.jpg"},
              {"id":"\(foundationID)","org_id":"\(fixture.orgID)","property_id":"\(fixture.property.id)",
               "session_id":"\(baseline.id)","created_at":"2026-11-22T21:30:00Z",
               "building":"B1","elevation":"South","detail_type":"Foundation","angle_index":1,
               "shot_key":"b1|south|foundation|1","capture_kind":"captured","is_guided":true,
               "upload_state":"uploaded","storage_bucket":"media","storage_path":"orgs/test/foundation.jpg"},
              {"id":"\(copiedOldID)","org_id":"\(fixture.orgID)","property_id":"\(fixture.property.id)",
               "session_id":"\(olderSessionID)","created_at":"2026-11-17T21:01:00Z",
               "building":"B1","elevation":"East","detail_type":"Elevation","angle_index":1,
               "shot_key":"b1|east|elevation|1","capture_kind":"captured","is_guided":true,
               "upload_state":"uploaded","storage_bucket":"media","storage_path":"orgs/test/old-east.jpg"},
              {"id":"\(oldSidewalkID)","org_id":"\(fixture.orgID)","property_id":"\(fixture.property.id)",
               "session_id":"\(followID)","created_at":"2026-11-23T10:00:00Z",
               "building":"B1","elevation":"West","detail_type":"Sidewalk","angle_index":2,
               "shot_key":"b1|west|sidewalk|2","supersedes_shot_id":"\(foundationID)",
               "is_guided":true,"upload_state":"uploaded","storage_bucket":"media",
               "storage_path":"orgs/test/older-sidewalk.jpg"},
              {"id":"\(sidewalkID)","org_id":"\(fixture.orgID)","property_id":"\(fixture.property.id)",
               "session_id":"\(followID)","created_at":"2026-11-23T12:46:00Z",
               "building":"B1","elevation":"West","detail_type":"Sidewalk","angle_index":2,
               "shot_key":"b1|west|sidewalk|2","supersedes_shot_id":"\(oldSidewalkID)",
               "is_guided":true,"upload_state":"uploaded","storage_bucket":"media",
               "storage_path":"orgs/test/sidewalk.jpg"},
              {"id":"\(orphanID)","org_id":"\(fixture.orgID)","property_id":"\(fixture.property.id)",
               "session_id":"\(followID)","created_at":"2026-11-23T11:00:00Z",
               "building":"B1","elevation":"East","detail_type":"Elevation","angle_index":1,
               "shot_key":"b1|east|elevation|1","capture_kind":"retake","is_guided":true,
               "upload_state":"uploaded","storage_bucket":"media","storage_path":"orgs/test/orphan.jpg"}
            ]
            """.utf8))

        let mergedCount = await fixture.appState.mergeRemoteOrdinaryGuidedReferences(
            remote, propertyID: fixture.property.id, activeOrganizationID: fixture.orgID
        )
        XCTAssertGreaterThan(mergedCount, 0)
        let rows = try fixture.deviceBStore.fetchGuidedShots(propertyID: fixture.property.id)
        XCTAssertEqual(
            Set(rows.compactMap { $0.shot?.id }), Set([entryID, sidewalkID]),
            "entry=\(entryID) foundation=\(foundationID) copiedOld=\(copiedOldID) oldSidewalk=\(oldSidewalkID) sidewalk=\(sidewalkID) orphan=\(orphanID)"
        )
        XCTAssertFalse(rows.contains { $0.shot?.id == orphanID })
    }

    func testExplicitPredecessorKeepsOrphanRetakeOffCurrentBaseline() throws {
        let baselineID = UUID()
        let baselineShotID = UUID()
        let orphanRootID = UUID()
        let orphanRetakeID = UUID()
        let orphanLatestID = UUID()
        let currentID = UUID()
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let rows = try decoder.decode([RemoteShotMetadataRecord].self, from: Data("""
        [
          {"id":"\(baselineShotID)","session_id":"\(baselineID)",
           "created_at":"2026-11-22T21:30:00Z","is_guided":true,
           "shot_key":"b1|north|entry / porch|2","capture_kind":"captured"},
          {"id":"\(orphanRootID)","created_at":"2026-11-23T02:38:00Z",
           "is_guided":true,"shot_key":"b1|east|pool|1","capture_kind":"retake"},
          {"id":"\(orphanRetakeID)","created_at":"2026-11-23T04:34:00Z",
           "is_guided":true,"shot_key":"b1|south|roofline|1","capture_kind":"captured",
           "logical_shot_identity":"other-session|flagged|no-issue|b1|north|entry / porch|2",
           "supersedes_shot_id":"\(orphanRootID)"},
          {"id":"\(orphanLatestID)","created_at":"2026-11-23T04:37:00Z",
           "is_guided":true,"shot_key":"b1|east|elevation|1","capture_kind":"retake",
           "supersedes_shot_id":"\(orphanRetakeID)"},
          {"id":"\(currentID)","created_at":"2026-11-23T12:48:00Z",
           "is_guided":true,"shot_key":"b1|west|sidewalk|2","capture_kind":"captured",
           "supersedes_shot_id":"\(baselineShotID)"}
        ]
        """.utf8))
        let eligible = AppState.currentGuidedRemoteShotIDs(
            rows, baselineSessionID: baselineID,
            baselineShotIDs: [baselineShotID],
            baselineShotKeys: ["b1|north|entry / porch|2"],
            baselineStartedAt: try XCTUnwrap(
                ISO8601DateFormatter().date(from: "2026-11-22T21:29:00Z")
            )
        )
        XCTAssertTrue(eligible.contains(currentID))
        XCTAssertFalse(eligible.contains(orphanRootID))
        XCTAssertFalse(eligible.contains(orphanRetakeID))
        XCTAssertFalse(eligible.contains(orphanLatestID))
    }

    func testHistoricalRecoveryDoesNotRecreateOrphanOutsideLatestBaseline() throws {
        let fixture = try makeFixture()
        _ = try fixture.deviceBStore.upsertSession(fixture.session)
        try saveMetadata(
            store: fixture.deviceBStore, property: fixture.property, session: fixture.session,
            orgID: fixture.orgID, shotID: fixture.shotID, issueID: fixture.issueID,
            guidedID: fixture.guidedID,
            shotUpdatedAt: Date(timeIntervalSinceReferenceDate: 130),
            issueLastSeenAt: Date(timeIntervalSinceReferenceDate: 130),
            guidedShotCapturedAt: Date(timeIntervalSinceReferenceDate: 120),
            note: "baseline", guidedTitle: "Baseline"
        )
        let baselineShotID = UUID()
        let baselinePath = "orgs/test/baseline-guided.jpg"
        let baselineShot = ShotMetadata(
            shotID: baselineShotID, propertyID: fixture.property.id,
            sessionID: fixture.session.id,
            createdAt: Date(timeIntervalSinceReferenceDate: 150),
            updatedAt: Date(timeIntervalSinceReferenceDate: 150),
            building: "A", elevation: "North", detailType: "Entry / Porch", angleIndex: 1,
            shotKey: "a|north|entry / porch|1", isGuided: true, isFlagged: false,
            issueID: nil, issueStatus: nil, noteText: nil, noteCategory: nil,
            originalFilename: "baseline.jpg", originalRelativePath: baselinePath,
            originalByteSize: 123, storageBucket: "media", storagePath: baselinePath,
            stampedFilename: nil, stampedRelativePath: nil, captureMode: nil,
            lens: nil, exifOrientation: nil, latitude: nil, longitude: nil,
            accuracyMeters: nil, imageWidth: nil, imageHeight: nil
        )
        var baselineMetadata = try fixture.deviceBStore.loadSessionMetadata(
            propertyID: fixture.property.id, sessionID: fixture.session.id
        )
        baselineMetadata.guidedShots = []
        baselineMetadata.shots.append(baselineShot)
        try fixture.deviceBStore.saveSessionMetadataAtomically(
            propertyID: fixture.property.id, sessionID: fixture.session.id,
            metadata: baselineMetadata
        )

        let follow = try fixture.deviceBStore.upsertSession(Session(
            propertyID: fixture.property.id, fullDocumentationMode: .followUp,
            startedAt: Date(timeIntervalSinceReferenceDate: 300), status: .completed,
            endedAt: Date(timeIntervalSinceReferenceDate: 400), isSealed: true
        ))
        // An older photo copied into a later session's metadata has that
        // session ID after normalization, but its capture time predates entry.
        // It must not become a new checkpoint or admit a later retake.
        let copiedRootID = UUID()
        let copiedRoot = ShotMetadata(
            shotID: copiedRootID, propertyID: fixture.property.id, sessionID: follow.id,
            createdAt: Date(timeIntervalSinceReferenceDate: 250),
            updatedAt: Date(timeIntervalSinceReferenceDate: 250),
            building: "A", elevation: "South", detailType: "Roofline", angleIndex: 1,
            shotKey: "a|south|roofline|1", isGuided: true, isFlagged: false,
            issueID: nil, issueStatus: nil, noteText: nil, noteCategory: nil,
            originalFilename: "copied.jpg", originalRelativePath: "orgs/test/copied.jpg",
            originalByteSize: 123, storageBucket: "media", storagePath: "orgs/test/copied.jpg",
            stampedFilename: nil, stampedRelativePath: nil, captureMode: nil,
            lens: nil, exifOrientation: nil, latitude: nil, longitude: nil,
            accuracyMeters: nil, imageWidth: nil, imageHeight: nil
        )
        let orphanShot = ShotMetadata(
            shotID: UUID(), propertyID: fixture.property.id, sessionID: follow.id,
            createdAt: Date(timeIntervalSinceReferenceDate: 350),
            updatedAt: Date(timeIntervalSinceReferenceDate: 350),
            building: "A", elevation: "East", detailType: "Elevation", angleIndex: 1,
            shotKey: "a|east|elevation|1", isGuided: true, isFlagged: false,
            issueID: nil, issueStatus: nil, captureKind: "retake",
            noteText: nil, noteCategory: nil, originalFilename: "orphan.jpg",
            originalRelativePath: "orgs/test/orphan.jpg", originalByteSize: 123,
            storageBucket: "media", storagePath: "orgs/test/orphan.jpg",
            stampedFilename: nil, stampedRelativePath: nil, captureMode: nil,
            lens: nil, exifOrientation: nil, latitude: nil, longitude: nil,
            accuracyMeters: nil, imageWidth: nil, imageHeight: nil,
            supersedesShotID: copiedRootID
        )
        var followMetadata = baselineMetadata
        followMetadata.sessionID = follow.id
        followMetadata.fullDocumentationMode = .followUp
        followMetadata.shots = [copiedRoot, orphanShot]
        try fixture.deviceBStore.saveSessionMetadataAtomically(
            propertyID: fixture.property.id, sessionID: follow.id,
            metadata: followMetadata
        )

        let rows = try fixture.deviceBStore.fetchGuidedShots(propertyID: fixture.property.id)
        XCTAssertTrue(rows.contains { $0.shot?.id == baselineShotID })
        XCTAssertFalse(rows.contains { $0.shot?.id == copiedRootID })
        XCTAssertFalse(rows.contains { $0.shot?.id == orphanShot.shotID })
    }

    func testRemoteGuidedReferenceAppearsWithoutAnyLocalSessionSnapshot() async throws {
        let fixture = try makeFixture()
        let guidedShotID = UUID()
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let remoteShots = try decoder.decode([RemoteShotMetadataRecord].self, from: Data(
            """
            [
              {
                "id": "\(fixture.shotID.uuidString)",
                "org_id": "\(fixture.orgID.uuidString)",
                "property_id": "\(fixture.property.id.uuidString)",
                "session_id": "\(fixture.session.id.uuidString)",
                "created_at": "2026-09-25T12:00:00Z",
                "building": "A",
                "elevation": "South",
                "detail_type": "Overview",
                "angle_index": 2,
                "is_guided": true,
                "is_flagged": true,
                "issue_id": "\(fixture.issueID.uuidString)",
                "issue_status": "active",
                "storage_bucket": "media",
                "storage_path": "orgs/test/flagged.jpg"
              },
              {
                "id": "\(guidedShotID.uuidString)",
                "org_id": "\(fixture.orgID.uuidString)",
                "property_id": "\(fixture.property.id.uuidString)",
                "session_id": "\(fixture.session.id.uuidString)",
                "created_at": "2026-09-25T12:01:00Z",
                "building": "A",
                "elevation": "South",
                "detail_type": "Overview",
                "angle_index": 1,
                "is_guided": true,
                "is_flagged": false,
                "storage_bucket": "media",
                "storage_path": "orgs/test/guided.jpg"
              }
            ]
            """.utf8
        ))

        _ = try fixture.deviceBStore.createObservation(Observation(
            id: fixture.issueID,
            propertyID: fixture.property.id,
            sessionID: nil,
            createdAt: Date(timeIntervalSince1970: 1_000),
            updatedAt: Date(timeIntervalSince1970: 1_000),
            statement: "Flagged issue",
            status: .active,
            linkedShotID: fixture.shotID
        ))
        XCTAssertTrue(try fixture.deviceBStore.fetchSessions(propertyID: fixture.property.id).isEmpty)
        XCTAssertEqual(
            fixture.appState.mergeRemoteFlaggedShotReferences(
                remoteShots,
                propertyID: fixture.property.id,
                activeOrganizationID: fixture.orgID
            ),
            1
        )
        let flagged = try XCTUnwrap(fixture.deviceBStore.fetchObservations(
            propertyID: fixture.property.id
        ).first)
        XCTAssertEqual(flagged.status, .active)
        XCTAssertEqual(flagged.linkedShotID, fixture.shotID)
        XCTAssertEqual(flagged.shots.map(\.id), [fixture.shotID])
        XCTAssertEqual(flagged.guidedShots.map(\.angleIndex), [2])
        XCTAssertEqual(flagged.guidedShots.first?.shot?.id, fixture.shotID)
        XCTAssertEqual(flagged.shots.first?.imageLocalIdentifier,
                       fixture.deviceBStore.sessionFolderURL(
                        propertyID: fixture.property.id,
                        sessionID: fixture.session.id
                       ).appendingPathComponent("Originals/flagged.jpg").path)
        let flaggedRequests = fixture.appState.fastRuntimeIssuePanelMediaHydrationRequests(
            propertyID: fixture.property.id,
            observations: [flagged]
        )
        XCTAssertEqual(flaggedRequests.count, 1)
        XCTAssertEqual(flaggedRequests.first?.sessionID, fixture.session.id)
        XCTAssertEqual(flaggedRequests.first?.shotID, fixture.shotID)
        XCTAssertEqual(flaggedRequests.first?.relativePathOverride, "Originals/flagged.jpg")
        XCTAssertEqual(
            fixture.appState.mergeRemoteFlaggedShotReferences(
                remoteShots,
                propertyID: fixture.property.id,
                activeOrganizationID: fixture.orgID
            ),
            0
        )
        let initialGuidedMergeCount = await fixture.appState.mergeRemoteOrdinaryGuidedReferences(
            remoteShots,
            propertyID: fixture.property.id,
            activeOrganizationID: fixture.orgID
        )
        XCTAssertEqual(initialGuidedMergeCount, 1)
        let priorFromOtherDevice = fixture.appState.fastRuntimeKnownRemoteGuidedPhotoIdentities(
            propertyID: fixture.property.id
        )
        XCTAssertTrue(priorFromOtherDevice.guidedShotKeys.contains("a|south|overview|1"))
        XCTAssertTrue(priorFromOtherDevice.guidedShotIDs.contains(guidedShotID))
        XCTAssertTrue(fixture.appState.fastRuntimePriorPhotoIdentities(
            propertyID: fixture.property.id,
            currentSessionID: UUID()
        ).guidedShotIDs.contains(guidedShotID))
        let replacement = AppState.FastRuntimeCaptureMetadataContext(
            building: "A", elevation: "South", detailType: "Overview", angleIndex: 1,
            shotKey: "a|south|overview|1", isGuided: true, isFlagged: false,
            captureIntentSource: "guided"
        )
        XCTAssertTrue(fixture.appState.fastRuntimeCaptureUpdatesPriorGuidedPhoto(
            replacement,
            priorGuidedShotKeys: priorFromOtherDevice.guidedShotKeys
        ))
        let rows = try fixture.deviceBStore.fetchGuidedShots(propertyID: fixture.property.id)
        XCTAssertEqual(rows.compactMap { $0.shot?.id }, [guidedShotID])
        let southAngles = fixture.appState.fastRuntimePropertyAngleReservations(
            propertyID: fixture.property.id
        ).filter { $0.building == "A" && $0.elevation == "South" && $0.detailType == "Overview" }
        XCTAssertEqual(Set(southAngles.map(\.angleIndex)), Set([1, 2]))
        XCTAssertEqual(rows.first?.referenceImagePath,
                       fixture.deviceBStore.sessionFolderURL(
                        propertyID: fixture.property.id,
                        sessionID: fixture.session.id
                       ).appendingPathComponent("Originals/guided.jpg").path)

        let panel = fixture.appState.fastRuntimePreviewSideControlPayload(
            propertyID: fixture.property.id,
            sessionType: .fullDocumentation
        )
        XCTAssertEqual(panel.guidedShots.map(\.id), [guidedShotID])
        let requests = fixture.appState.fastRuntimeGuidedPanelMediaHydrationRequests(
            propertyID: fixture.property.id,
            guidedShots: panel.guidedShots
        )
        XCTAssertEqual(requests.count, 1)
        XCTAssertEqual(requests.first?.sessionID, fixture.session.id)
        XCTAssertEqual(requests.first?.shotID, guidedShotID)
        XCTAssertEqual(requests.first?.relativePathOverride, "Originals/guided.jpg")
        let repeatGuidedMergeCount = await fixture.appState.mergeRemoteOrdinaryGuidedReferences(
            remoteShots,
            propertyID: fixture.property.id,
            activeOrganizationID: fixture.orgID
        )
        XCTAssertEqual(repeatGuidedMergeCount, 0)
        XCTAssertEqual(try fixture.deviceBStore.fetchGuidedShots(propertyID: fixture.property.id).count, 1)
    }

    func testFlaggedPanelHydratesNewestPunchlistShotWithoutLocalSessions() throws {
        let fixture = try makeFixture()
        let newerSessionID = UUID()
        let newerShotID = UUID()
        _ = try fixture.deviceBStore.createObservation(Observation(
            id: fixture.issueID,
            propertyID: fixture.property.id,
            sessionID: nil,
            createdAt: Date(timeIntervalSince1970: 1_000),
            updatedAt: Date(timeIntervalSince1970: 1_000),
            statement: "Flagged issue",
            status: .active,
            linkedShotID: fixture.shotID
        ))

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let remoteShots = try decoder.decode([RemoteShotMetadataRecord].self, from: Data(
            """
            [
              {
                "id": "\(fixture.shotID.uuidString)",
                "org_id": "\(fixture.orgID.uuidString)",
                "property_id": "\(fixture.property.id.uuidString)",
                "session_id": "\(fixture.session.id.uuidString)",
                "created_at": "2026-09-23T12:00:00Z",
                "is_flagged": true,
                "issue_id": "\(fixture.issueID.uuidString)",
                "storage_bucket": "media",
                "storage_path": "orgs/test/original-flagged.jpg"
              },
              {
                "id": "\(newerShotID.uuidString)",
                "org_id": "\(fixture.orgID.uuidString)",
                "property_id": "\(fixture.property.id.uuidString)",
                "session_id": "\(newerSessionID.uuidString)",
                "created_at": "2026-09-25T12:00:00Z",
                "is_flagged": true,
                "issue_id": "\(fixture.issueID.uuidString)",
                "storage_bucket": "media",
                "storage_path": "orgs/test/newer-punchlist.jpg"
              }
            ]
            """.utf8
        ))

        XCTAssertTrue(try fixture.deviceBStore.fetchSessions(propertyID: fixture.property.id).isEmpty)
        XCTAssertEqual(
            fixture.appState.mergeRemoteFlaggedShotReferences(
                remoteShots,
                propertyID: fixture.property.id,
                activeOrganizationID: fixture.orgID
            ),
            2
        )
        let observation = try XCTUnwrap(fixture.deviceBStore.fetchObservations(
            propertyID: fixture.property.id
        ).first)
        XCTAssertEqual(observation.status, .active)
        XCTAssertEqual(observation.linkedShotID, fixture.shotID)
        XCTAssertEqual(Set(observation.shots.map(\.id)), Set([fixture.shotID, newerShotID]))
        let requests = fixture.appState.fastRuntimeIssuePanelMediaHydrationRequests(
            propertyID: fixture.property.id,
            observations: [observation]
        )
        XCTAssertEqual(requests.count, 1)
        XCTAssertEqual(requests.first?.sessionID, newerSessionID)
        XCTAssertEqual(requests.first?.shotID, newerShotID)
        XCTAssertEqual(requests.first?.relativePathOverride, "Originals/newer-punchlist.jpg")
    }

    func testMissingSnapshotDoesNotCorruptLocalProperty() async throws {
        let fixture = try makeFixture(rows: { _ in [] })

        let result = await fixture.appState.hydrateMetadataFromLatestVerifiedSessionSnapshotForPropertyOpen(
            propertyID: fixture.property.id,
            activeOrganizationID: fixture.orgID
        )

        XCTAssertFalse(result.allowed)
        XCTAssertEqual(result.blockedReason, "snapshot_row_not_found")
        XCTAssertTrue(try fixture.deviceBStore.fetchSessions(propertyID: fixture.property.id).isEmpty)
        XCTAssertTrue(try fixture.deviceBStore.fetchGuidedShots(propertyID: fixture.property.id).isEmpty)
        XCTAssertTrue(try fixture.deviceBStore.fetchObservations(propertyID: fixture.property.id).isEmpty)
    }

    func testRelaunchRetryRemainsIdempotent() async throws {
        let fixture = try makeFixture(ordinaryGuided: true)

        _ = await fixture.appState.hydrateMetadataFromLatestVerifiedSessionSnapshotForPropertyOpen(
            propertyID: fixture.property.id,
            activeOrganizationID: fixture.orgID
        )
        let relaunched = AppState(
            localStore: fixture.deviceBStore,
            userDefaults: makeDefaults(),
            environment: environment(),
            sessionSnapshotRowsFetchOverride: { _, _, _ in [fixture.row] },
            sessionSnapshotStorageDownloadOverride: { _, _ in fixture.object.payloadData },
            disableCloudBackupForTests: true
        )
        relaunched.selectedPropertyID = fixture.property.id
        relaunched._debugSetOrganizationContextForTests(
            memberships: [ActiveOrganizationMembership(id: fixture.orgID, name: "2C28 Org", role: "admin")],
            activeOrganizationID: fixture.orgID,
            ready: true
        )
        relaunched._debugRefreshPropertiesLocallyForTests()

        _ = await relaunched.hydrateMetadataFromLatestVerifiedSessionSnapshotForPropertyOpen(
            propertyID: fixture.property.id,
            activeOrganizationID: fixture.orgID
        )

        XCTAssertEqual(try fixture.deviceBStore.fetchSessions(propertyID: fixture.property.id).count, 1)
        XCTAssertEqual(try fixture.deviceBStore.fetchGuidedShots(propertyID: fixture.property.id).count, 1)
        XCTAssertEqual(try fixture.deviceBStore.fetchObservations(propertyID: fixture.property.id).count, 0)
    }

    func testAutomaticRecallDoesNotChangeCanonicalActivationOrReadDiagnostics() async throws {
        let fixture = try makeFixture()

        _ = await fixture.appState.hydrateMetadataFromLatestVerifiedSessionSnapshotForPropertyOpen(
            propertyID: fixture.property.id,
            activeOrganizationID: fixture.orgID
        )

        let diagnostics = fixture.appState._debugLocalDiagnosticsForTests().sessionSnapshotUpload
        XCTAssertNil(diagnostics.lastCanonicalReadDiagnosticsAt)
        XCTAssertFalse(diagnostics.lastCanonicalCandidateActivationAllowed)
        XCTAssertEqual(diagnostics.lastCanonicalCandidateActivationActiveSource, "local")
        XCTAssertFalse(diagnostics.lastCanonicalCandidateOverlayBuilt)
        XCTAssertFalse(diagnostics.runtimeSelectedSessionQAAuthAuthorized)
        XCTAssertEqual(diagnostics.lastSelectedSessionValidationPipelineState, "not_started")
    }
}
