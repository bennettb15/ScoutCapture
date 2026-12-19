import XCTest
@testable import ScoutCapture

@MainActor
private final class EmptyDraftCheckpointRepository: DraftCheckpointRepository {
    private(set) var fetchCount = 0
    private(set) var claimCount = 0

    func insert(_ row: AppState.SessionSnapshotUploadRow) async throws {}

    func fetch(
        snapshotID: UUID?, propertyID: UUID?, sessionID: UUID?,
        limit: Int, offset: Int
    ) async throws -> [AppState.SessionSnapshotUploadRow] {
        fetchCount += 1
        return []
    }

    func claimOpenSavedDraftCapture(
        propertyID: UUID, sessionID: UUID, deviceID: String
    ) async throws -> String { "claimed" }

    func releaseSavedDraftCaptureOccupancy(
        propertyID: UUID, sessionID: UUID, deviceID: String
    ) async throws -> String { "released" }

    func count(sessionID: UUID) async throws -> Int { 0 }

    func claimRecoveredDraft(
        propertyID: UUID, sessionID: UUID, snapshotID: UUID, deviceID: String,
        missingOriginalShotCount: Int
    ) async throws -> String {
        claimCount += 1
        return "not_claimed"
    }
}

@MainActor
final class DraftCheckpointRepositoryTests: XCTestCase {
    private func assertRecoveryDeniedBeforeCheckpointLookup(
        signedInUserID: UUID,
        ownerUserID: UUID,
        heartbeatAt: Date
    ) async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("DraftRecoveryOwnershipTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "DraftRecoveryOwnershipTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "supabase_enabled")

        let orgID = UUID()
        let propertyID = UUID()
        let sessionID = UUID()
        let store = LocalStore(testStorageRootURL: root)
        _ = try store.createOrganization(Organization(id: orgID, name: "Recovery Test"))
        _ = try store.createProperty(Property(id: propertyID, orgId: orgID, name: "Recovery Property"))
        let repository = EmptyDraftCheckpointRepository()
        let appState = AppState(
            localStore: store,
            userDefaults: defaults,
            environment: [:],
            draftCheckpointRepository: repository,
            disableCloudBackupForTests: true
        )
        defer { appState.shutdown() }
        appState._debugSetOrganizationContextForTests(
            memberships: [ActiveOrganizationMembership(id: orgID, name: "Recovery Test", role: "admin")],
            activeOrganizationID: orgID,
            ready: true
        )
        appState._debugSetOfflineReplayEnvironmentForTests(
            activeOrganizationID: orgID,
            authenticatedUserID: signedInUserID
        )
        appState._debugRefreshPropertiesLocallyForTests()
        appState._debugReplacePropertyStatusCacheWithoutReconcileForTests([
            AppState.PropertyStatusRecord(
                propertyID: propertyID,
                orgID: orgID,
                status: .draft,
                activeSessionID: sessionID,
                draftSessionID: sessionID,
                pendingExportSessionID: nil,
                lastExportedSessionID: nil,
                ownerUserID: ownerUserID,
                ownerDeviceID: "other-active-installation",
                heartbeatAt: heartbeatAt,
                updatedAt: heartbeatAt,
                updatedBy: ownerUserID,
                statusReason: "ownership_test",
                revision: 1
            )
        ])

        let recovered = await appState.tryRecoverVerifiedDraftForPropertyTap(propertyID: propertyID)
        XCTAssertFalse(recovered)
        XCTAssertEqual(repository.fetchCount, 0)
        XCTAssertEqual(repository.claimCount, 0)
    }

    func testCheckpointRowKeepsSupabaseJSONAndActorAliases() throws {
        let userID = UUID()
        let actor = DraftCheckpointActorIdentity(userID: userID, email: " tester@example.com ")
        let media = DraftCheckpointMediaManifestItem(
            id: UUID(), originalFilenamePreview: "photo.jpg",
            originalRelativePathPresent: true, originalByteSize: 123,
            localOriginalExists: true, storageBucketPresent: true,
            storagePathPresent: true, checksumPresent: true, storageByteSize: 123,
            capturedByUserID: userID, capturedByEmail: "tester@example.com",
            uploadedByUserID: userID, uploadedByEmail: "tester@example.com"
        )
        let row = DraftCheckpointRow(
            id: UUID(), orgID: UUID(), propertyID: UUID(), sessionID: UUID(),
            snapshotKind: "draft", snapshotSchemaVersion: 1,
            sessionMetadataSchemaVersion: 1, trigger: "test", sessionStatus: "draft",
            isSealed: false, exportedAt: nil, firstDeliveredAt: nil,
            reExportExpiresAt: nil, payloadStorageBucket: "drafts",
            payloadStoragePath: "test/snapshot.json", payloadByteSize: 123,
            rawSessionJSONSHA256: "raw", snapshotPayloadSHA256: "payload",
            manifest: DraftCheckpointManifest(media: [media], actor: actor),
            shotCount: 1, issueCount: 0, guidedCount: 1, mediaManifestCount: 1,
            missingLocalOriginalsCount: 0, supabaseStorageMetadataCount: 1,
            createdBy: userID, updatedBy: userID,
            createdAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(row)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object["org_id"] as? String, row.orgID.uuidString)
        XCTAssertEqual(object["payload_storage_path"] as? String, "test/snapshot.json")
        let manifest = try XCTUnwrap(object["manifest"] as? [String: Any])
        let encodedActor = try XCTUnwrap(manifest["actor"] as? [String: Any])
        XCTAssertEqual(encodedActor["user_id"] as? String, userID.uuidString)
        XCTAssertEqual(encodedActor["userId"] as? String, userID.uuidString)
        XCTAssertEqual(encodedActor["email"] as? String, "tester@example.com")

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        XCTAssertEqual(try decoder.decode(DraftCheckpointRow.self, from: data), row)
        XCTAssertEqual(try decoder.decode(AppState.SessionSnapshotUploadRow.self, from: data), row)
    }

    func testDifferentAccountCannotStartDraftRecovery() async throws {
        try await assertRecoveryDeniedBeforeCheckpointLookup(
            signedInUserID: UUID(),
            ownerUserID: UUID(),
            heartbeatAt: Date(timeIntervalSinceNow: -15 * 60)
        )
    }

    func testRecentlySavedSameAccountDraftIsEligibleForExplicitMove() {
        let accountID = UUID()
        let orgID = UUID()
        let propertyID = UUID()
        let sessionID = UUID()
        let record = AppState.PropertyStatusRecord(
            propertyID: propertyID, orgID: orgID, status: .draft,
            activeSessionID: sessionID, draftSessionID: sessionID,
            pendingExportSessionID: nil, lastExportedSessionID: nil,
            ownerUserID: accountID, ownerDeviceID: "ipad-installation",
            heartbeatAt: Date(), updatedAt: Date(), updatedBy: accountID,
            statusReason: "saved_draft", revision: 1
        )
        XCTAssertTrue(AppState.canAttemptVerifiedDraftMove(
            record: record, organizationID: orgID,
            actorID: accountID, deviceID: "iphone-installation"
        ))
        XCTAssertFalse(AppState.canAttemptVerifiedDraftMove(
            record: record, organizationID: orgID,
            actorID: UUID(), deviceID: "iphone-installation"
        ))
        XCTAssertFalse(AppState.canAttemptVerifiedDraftMove(
            record: record, organizationID: orgID,
            actorID: accountID, deviceID: "ipad-installation"
        ))
    }

    func testSavedDraftMovePolicyRequiresVerifiedSavedOwnership() {
        let policy = SavedDraftMoveEligibility()
        let actorID = UUID()
        let organizationID = UUID()
        let sessionID = UUID()
        func record(
            organization: UUID = UUID(),
            phase: PropertyStatusPhase = .draft,
            draftID: UUID? = nil,
            ownerID: UUID? = nil,
            deviceID: String? = "ipad-installation",
            reason: String = "saved_draft",
            updatedBy: UUID? = nil
        ) -> PropertyStatusSnapshot {
            PropertyStatusSnapshot(
                propertyID: UUID(), orgID: organization, status: phase,
                activeSessionID: draftID, draftSessionID: draftID,
                pendingExportSessionID: nil, lastExportedSessionID: nil,
                ownerUserID: ownerID, ownerDeviceID: deviceID,
                heartbeatAt: Date(), updatedAt: Date(), updatedBy: updatedBy,
                statusReason: reason, revision: 1
            )
        }
        func eligible(_ status: PropertyStatusSnapshot) -> Bool {
            policy.canMove(record: status, organizationID: organizationID,
                           actorID: actorID, deviceID: "iphone-installation")
        }
        XCTAssertTrue(eligible(record(organization: organizationID, draftID: sessionID,
                                      ownerID: UUID(), reason: "team_draft_ready")))
        XCTAssertFalse(eligible(record(organization: organizationID, draftID: sessionID,
                                       ownerID: actorID, reason: "team_draft_saving")))
        XCTAssertFalse(eligible(record(organization: UUID(), draftID: sessionID,
                                       ownerID: UUID(), reason: "team_draft_ready")))
        XCTAssertTrue(eligible(record(organization: organizationID, draftID: sessionID,
                                      ownerID: actorID)))
        XCTAssertTrue(eligible(record(organization: organizationID, draftID: sessionID,
                                      updatedBy: actorID)))
        XCTAssertFalse(eligible(record(organization: UUID(), draftID: sessionID,
                                       ownerID: actorID)))
        XCTAssertFalse(eligible(record(organization: organizationID, phase: .pendingExport,
                                       draftID: sessionID, ownerID: actorID)))
        XCTAssertFalse(eligible(record(organization: organizationID, ownerID: actorID)))
        XCTAssertFalse(eligible(record(organization: organizationID, draftID: sessionID,
                                       ownerID: actorID, deviceID: "  ")))
        XCTAssertFalse(eligible(record(organization: organizationID, draftID: sessionID,
                                       ownerID: UUID(), updatedBy: actorID)))
    }

    func testVerifiedDraftCheckpointSelectorRejectsIncompleteOrForeignRows() {
        let selector = VerifiedDraftCheckpointSelector()
        let organizationID = UUID()
        let propertyID = UUID()
        let sessionID = UUID()
        let actorID = UUID()
        func row(
            id: UUID = UUID(), organization: UUID? = nil, property: UUID? = nil,
            session: UUID? = nil, kind: String = "draft", phase: String = "draft",
            sealed: Bool = false, actor: UUID? = nil, shots: Int = 1,
            manifestCount: Int = 1, storageCount: Int = 1,
            missingOriginals: Int = 0
        ) -> DraftCheckpointRow {
            DraftCheckpointRow(
                id: id, orgID: organization ?? organizationID,
                propertyID: property ?? propertyID, sessionID: session ?? sessionID,
                snapshotKind: kind, snapshotSchemaVersion: 1,
                sessionMetadataSchemaVersion: 1, trigger: "test",
                sessionStatus: phase, isSealed: sealed,
                exportedAt: nil, firstDeliveredAt: nil, reExportExpiresAt: nil,
                payloadStorageBucket: "drafts", payloadStoragePath: "test/snapshot.json",
                payloadByteSize: 123, rawSessionJSONSHA256: "raw",
                snapshotPayloadSHA256: "payload",
                manifest: DraftCheckpointManifest(media: []),
                shotCount: shots, issueCount: 0, guidedCount: 0,
                mediaManifestCount: manifestCount,
                missingLocalOriginalsCount: missingOriginals,
                supabaseStorageMetadataCount: storageCount,
                createdBy: actor ?? actorID, updatedBy: actorID,
                createdAt: Date(timeIntervalSince1970: 1_700_000_000)
            )
        }
        let rejected = [
            row(organization: UUID()), row(property: UUID()), row(session: UUID()),
            row(kind: "completed"), row(phase: "completed"), row(sealed: true),
            row(actor: UUID()), row(shots: -1), row(manifestCount: 0),
            row(storageCount: 0), row(missingOriginals: 1)
        ]
        func selected(_ rows: [DraftCheckpointRow]) -> DraftCheckpointRow? {
            selector.select(from: rows, organizationID: organizationID,
                            propertyID: propertyID, sessionID: sessionID, actorID: actorID)
        }
        XCTAssertNil(selected(rejected))
        let valid = row()
        XCTAssertEqual(selected(rejected + [valid]), valid)
        let secondValid = row()
        XCTAssertEqual(selected([valid, secondValid]), valid)
        XCTAssertNotNil(selected([row(shots: 0, manifestCount: 0, storageCount: 0)]))
    }

    func testSnapshotLookupUsesInjectedRepositoryWithoutSupabaseClient() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("DraftCheckpointRepositoryTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "DraftCheckpointRepositoryTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(false, forKey: "supabase_enabled")
        let repository = EmptyDraftCheckpointRepository()
        let appState = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            userDefaults: defaults,
            environment: [:],
            draftCheckpointRepository: repository,
            disableCloudBackupForTests: true
        )
        defer { appState.shutdown() }

        let result = await appState.validateLatestSessionSnapshotRestoreDiagnostics()
        XCTAssertEqual(result.result, .noSnapshotFound)
        XCTAssertEqual(repository.fetchCount, 1)
    }
}
