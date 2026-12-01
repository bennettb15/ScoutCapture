import XCTest
@testable import ScoutCapture

final class Phase2C26PFlaggedObservationReplayTests: XCTestCase {
    private let orgID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
    private let propertyID = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
    private let sessionID = UUID(uuidString: "33333333-3333-3333-3333-333333333333")!
    private let issueID = UUID(uuidString: "44444444-4444-4444-4444-444444444444")!
    private let shotID = UUID(uuidString: "55555555-5555-5555-5555-555555555555")!

    private struct AppFixture {
        let appState: AppState
        let defaults: UserDefaults
        let suiteName: String
        let storageRoot: URL
    }

    @MainActor
    private func makeAppFixture(
        environment: [String: String] = [:],
        canonicalReadRemoteSnapshotFetchOverride: AppState.CanonicalReadRemoteSnapshotFetchOverride? = nil
    ) throws -> AppFixture {
        let suiteName = "Phase2C26PFlaggedObservationReplayTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName) ?? .standard
        defaults.removePersistentDomain(forName: suiteName)
        defaults.set(false, forKey: "supabase_enabled")
        defaults.set(false, forKey: "shadow_write_enabled")
        defaults.set(false, forKey: "supabase_read_enabled")
        defaults.set(false, forKey: "supabase_property_read_enabled")
        defaults.set(false, forKey: "media_supabase_upload_enabled")
        defaults.set(false, forKey: "sync_delta_enabled")

        let storageRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("ScoutCapture-2C26P-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: storageRoot, withIntermediateDirectories: true)
        let appState = AppState(
            localStore: LocalStore(testStorageRootURL: storageRoot),
            userDefaults: defaults,
            environment: environment,
            canonicalReadRemoteSnapshotFetchOverride: canonicalReadRemoteSnapshotFetchOverride,
            disableCloudBackupForTests: true
        )
        return AppFixture(
            appState: appState,
            defaults: defaults,
            suiteName: suiteName,
            storageRoot: storageRoot
        )
    }

    @MainActor
    private func tearDownAppFixture(_ fixture: AppFixture) {
        fixture.appState.shutdown()
        fixture.defaults.removePersistentDomain(forName: fixture.suiteName)
        try? FileManager.default.removeItem(at: fixture.storageRoot)
    }

    private var selectedSessionReplayEnvironment: [String: String] {
        [
            SupabaseRuntimeConfiguration.canonicalReadCandidateEnabledEnvKey: "true",
            SupabaseRuntimeConfiguration.canonicalReadCandidateOrgAllowlistEnvKey: orgID.uuidString,
            SupabaseRuntimeConfiguration.canonicalReadCandidatePropertyAllowlistEnvKey: propertyID.uuidString,
            SupabaseRuntimeConfiguration.canonicalReadCandidateSessionAllowlistEnvKey: sessionID.uuidString
        ]
    }

    private var selectedSessionReplayProductionValidationEnvironment: [String: String] {
        var environment = selectedSessionReplayEnvironment
        environment["SCOUTCAPTURE_SUPABASE_URL"] = "https://\(SupabaseRuntimeConfiguration.productionSnapshotValidationProjectRef).supabase.co"
        environment["SCOUTCAPTURE_SUPABASE_ANON_KEY"] = "production-validation-anon-key"
        environment[SupabaseRuntimeConfiguration.productionSnapshotValidationEnvKey] = "true"
        return environment
    }

    @MainActor
    private func configureSelectedSessionReplayFixture(_ fixture: AppFixture) {
        _ = try? fixture.appState.sharedLocalStore.createOrganization(
            Organization(id: orgID, name: "Replay Org")
        )
        _ = try? fixture.appState.sharedLocalStore.createProperty(
            Property(
                id: propertyID,
                orgId: orgID,
                clientName: nil,
                clientPhone: nil,
                clientEmail: nil,
                name: "Replay Property",
                address: nil,
                street: nil,
                city: nil,
                state: nil,
                zip: nil
            )
        )
        let selectedSession = Session(
            id: sessionID,
            propertyID: propertyID,
            startedAt: Date(timeIntervalSinceReferenceDate: 10_000),
            status: .completed,
            endedAt: Date(timeIntervalSinceReferenceDate: 10_600),
            isSealed: true
        )
        _ = try? fixture.appState.sharedLocalStore.upsertSession(selectedSession)
        fixture.appState._debugRefreshPropertiesLocallyForTests()
        fixture.appState._debugSetOrganizationContextForTests(
            memberships: [
                ActiveOrganizationMembership(
                    id: orgID,
                    name: "Replay Org",
                    role: "owner"
                )
            ],
            activeOrganizationID: orgID,
            ready: true
        )
        fixture.appState.selectedPropertyID = propertyID
        fixture.appState.currentSession = selectedSession
        var diagnostics = fixture.appState._debugLocalDiagnosticsForTests()
        diagnostics.sessionSnapshotUpload.lastCanonicalReadDiagnosticsVerifiedOrgID = orgID
        diagnostics.sessionSnapshotUpload.lastCanonicalReadDiagnosticsPropertyID = propertyID
        diagnostics.sessionSnapshotUpload.lastCanonicalReadDiagnosticsSessionID = sessionID
        diagnostics.sessionSnapshotUpload.lastCanonicalReadDiagnosticsParentOrgConsistent = true
        diagnostics.sessionSnapshotUpload.lastCanonicalReadDiagnosticsParentPropertyConsistent = true
        diagnostics.sessionSnapshotUpload.lastCanonicalReadDiagnosticsLocalIssueObservationCount = 1
        diagnostics.sessionSnapshotUpload.lastCanonicalReadDiagnosticsRemoteIssueObservationCount = 0
        diagnostics.sessionSnapshotUpload.lastMissingChildCount = 1
        diagnostics.sessionSnapshotUpload.lastNormalizedParityGapTaxonomy = [
            AppState.NormalizedParityGap.missingRemoteChildren.rawValue
        ]
        diagnostics.sessionSnapshotUpload.lastMissingRemoteEntityClassification = "missing_remote_children"
        diagnostics.sessionSnapshotUpload.lastNormalizedBackfillEligible = true
        diagnostics.sessionSnapshotUpload.lastNormalizedBackfillPlannedObservationUpserts = 1
        diagnostics.sessionSnapshotUpload.lastNormalizedBackfillExecutedEntityCount = 0
        diagnostics.sessionSnapshotUpload.lastNormalizedBackfillSkippedEntityCount = 0
        diagnostics.sessionSnapshotUpload.lastNormalizedBackfillProductionBlocked = true
        diagnostics.sessionSnapshotUpload.lastCanonicalReadCandidateProductionWideEnabled = false
        diagnostics.sessionSnapshotUpload.lastCanonicalCandidateActivationActiveSource = "local"
        diagnostics.sessionSnapshotUpload.lastCanonicalCandidateActivationScope = "selected_session_only"
        diagnostics.sessionSnapshotUpload.lastCanonicalCandidateActivationProductionBlocked = true
        fixture.appState._debugSetLocalDiagnosticsForTests(diagnostics)
    }

    @MainActor
    private func selectDifferentSessionDuringReplay(_ fixture: AppFixture) -> (propertyID: UUID, sessionID: UUID) {
        let otherPropertyID = UUID(uuidString: "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa")!
        let otherSessionID = UUID(uuidString: "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb")!
        _ = try? fixture.appState.sharedLocalStore.createProperty(
            Property(
                id: otherPropertyID,
                orgId: orgID,
                clientName: nil,
                clientPhone: nil,
                clientEmail: nil,
                name: "Wrong Replay Property",
                address: nil,
                street: nil,
                city: nil,
                state: nil,
                zip: nil
            )
        )
        let otherSession = Session(
            id: otherSessionID,
            propertyID: otherPropertyID,
            startedAt: Date(timeIntervalSinceReferenceDate: 20_000),
            status: .completed,
            endedAt: Date(timeIntervalSinceReferenceDate: 20_600),
            isSealed: true
        )
        _ = try? fixture.appState.sharedLocalStore.upsertSession(otherSession)
        fixture.appState._debugRefreshPropertiesLocallyForTests()
        fixture.appState.selectedPropertyID = otherPropertyID
        fixture.appState.currentSession = otherSession
        return (otherPropertyID, otherSessionID)
    }

    private func canonicalRemoteSnapshot(
        propertyID: UUID,
        sessionID: UUID,
        status: String = "completed",
        shotCount: Int = 10,
        observationCount: Int = 1,
        updatedAt: Date = Date(timeIntervalSinceReferenceDate: 11_900)
    ) -> AppState.CanonicalReadRemoteSnapshot {
        AppState.CanonicalReadRemoteSnapshot(
            properties: [
                AppState.CanonicalReadRemotePropertyRow(
                    id: propertyID,
                    orgID: orgID,
                    updatedAt: updatedAt,
                    revision: 1,
                    deletedAt: nil
                )
            ],
            sessions: [
                AppState.CanonicalReadRemoteSessionRow(
                    id: sessionID,
                    orgID: orgID,
                    propertyID: propertyID,
                    status: status,
                    updatedAt: updatedAt,
                    revision: 1,
                    deletedAt: nil
                )
            ],
            shots: (0..<shotCount).map { _ in
                AppState.CanonicalReadRemoteShotRow(id: UUID(), sessionID: sessionID, deletedAt: nil)
            },
            observations: (0..<observationCount).map { index in
                AppState.CanonicalReadRemoteObservationRow(
                    id: index == 0 ? issueID : UUID(),
                    orgID: orgID,
                    propertyID: propertyID,
                    sessionID: sessionID,
                    updatedAt: Date(timeIntervalSinceReferenceDate: 10_250),
                    deletedAt: nil
                )
            }
        )
    }

    private func completedLocalSession(
        propertyID: UUID? = nil,
        sessionID: UUID? = nil
    ) -> Session {
        Session(
            id: sessionID ?? self.sessionID,
            propertyID: propertyID ?? self.propertyID,
            startedAt: Date(timeIntervalSinceReferenceDate: 10_000),
            status: .completed,
            endedAt: Date(timeIntervalSinceReferenceDate: 10_600),
            isSealed: true
        )
    }

    private func remoteLifecycleSession(
        orgID: UUID? = nil,
        propertyID: UUID? = nil,
        sessionID: UUID? = nil,
        status: String = "draft",
        completedAt: Date? = nil,
        exportedAt: Date? = nil,
        isSealed: Bool? = false,
        firstDeliveredAt: Date? = nil,
        reExportExpiresAt: Date? = nil,
        updatedAt: Date? = Date(timeIntervalSinceReferenceDate: 10_100),
        deletedAt: Date? = nil
    ) -> AppState.NormalizedSessionLifecycleRemoteRow {
        AppState.NormalizedSessionLifecycleRemoteRow(
            id: sessionID ?? self.sessionID,
            orgID: orgID ?? self.orgID,
            propertyID: propertyID ?? self.propertyID,
            status: status,
            completedAt: completedAt,
            exportedAt: exportedAt,
            isSealed: isSealed,
            firstDeliveredAt: firstDeliveredAt,
            reExportExpiresAt: reExportExpiresAt,
            updatedAt: updatedAt,
            deletedAt: deletedAt
        )
    }

    private func passingPackageValidationReport(
        scope: AppState.ProductionCohortApprovalScope? = nil,
        packageBlockers: [String] = [],
        rollbackBlockers: [String] = []
    ) -> AppState.LocalHealthSessionSnapshotPackageValidationReport {
        let checkedAt = Date(timeIntervalSinceReferenceDate: 9_500)
        let snapshotID = UUID(uuidString: "77777777-7777-7777-7777-777777777777")!
        let targetScope = scope ?? AppState.ProductionCohortApprovalScope(
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID
        )
        let packageParity = AppState.ProductionSingleSessionSnapshotPackageParityValidation(
            checkedAt: checkedAt,
            state: packageBlockers.isEmpty ? .testOnlyPackageParityPassed : .blocked,
            blockers: packageBlockers,
            targetScope: targetScope,
            snapshotID: snapshotID,
            restoreDiagnosticsPassed: packageBlockers.isEmpty,
            rowObjectChecksumSchemaParentFreshnessPassed: packageBlockers.isEmpty,
            scopeMatched: packageBlockers.isEmpty,
            hydrationSucceeded: packageBlockers.isEmpty,
            hydratedMetadataMatchesSnapshotEvidence: packageBlockers.isEmpty,
            hydratedShotIDsMatchSnapshotEvidence: packageBlockers.isEmpty,
            hydratedIssueIDsMatchSnapshotEvidence: packageBlockers.isEmpty,
            hydratedGuidedIDsMatchSnapshotEvidence: packageBlockers.isEmpty,
            mediaManifestCount: 1,
            mediaRetrievalAcceptedCount: 1,
            mediaRestorationAcceptedCount: 1,
            mediaChecksumParityPassed: packageBlockers.isEmpty,
            candidateEvidenceReady: packageBlockers.isEmpty,
            overlayEvidenceReady: packageBlockers.isEmpty,
            overlayComparisonMatchesHydratedPackage: packageBlockers.isEmpty,
            fallbackRetained: true,
            activeSourceRemainsLocal: true,
            productionReadsBlocked: true,
            broadCanonicalReadsBlocked: true,
            remoteStateWritesBlocked: true,
            realLocalUserStateWritesBlocked: true,
            originalsOverwriteBlocked: true,
            originalsPreserved: true,
            rollbackCleanupVerified: true,
            noProductionBehaviorChangedText: "test package evidence only; no production behavior changed"
        )
        let rollback = AppState.ProductionSingleSessionFullyRestoredPackageRollbackValidation(
            checkedAt: checkedAt,
            state: rollbackBlockers.isEmpty ? .testOnlyFullyRestoredPackageRollbackPassed : .blocked,
            blockers: rollbackBlockers,
            targetScope: targetScope,
            snapshotID: snapshotID,
            restoreDiagnosticsPassed: rollbackBlockers.isEmpty,
            hydrationSucceeded: rollbackBlockers.isEmpty,
            mediaRetrievalSucceeded: rollbackBlockers.isEmpty,
            mediaRestorationSucceeded: rollbackBlockers.isEmpty,
            mediaRollbackSucceeded: rollbackBlockers.isEmpty,
            preHydrationFixtureFingerprint: "pre-fixture",
            restoredFixtureFingerprint: "pre-fixture",
            preHydrationLocalFixtureRestored: rollbackBlockers.isEmpty,
            generatedRecoveredMediaArtifactsRemoved: true,
            generatedPackageCandidateArtifactsRemoved: true,
            originalsPreserved: true,
            fallbackRetained: true,
            activeSourceRemainsLocal: true,
            productionReadsBlocked: true,
            broadCanonicalReadsBlocked: true,
            activationBlocked: true,
            remoteStateWritesBlocked: true,
            realLocalUserStateWritesBlocked: true,
            exportSealSyncMediaICloudUnchanged: true,
            schemaRLSDataUnchanged: true,
            noProductionBehaviorChangedText: "test rollback evidence only; no production behavior changed"
        )
        return AppState.LocalHealthSessionSnapshotPackageValidationReport(
            checkedAt: checkedAt,
            targetScope: targetScope,
            snapshotID: snapshotID,
            packageParity: packageParity,
            fullyRestoredRollback: rollback,
            packageParityReportText: "package parity passed",
            fullyRestoredRollbackReportText: "fully restored rollback passed",
            combinedReportText: "package parity passed\nfully restored rollback passed"
        )
    }

    private func metadata(
        orgID: UUID? = nil,
        propertyID: UUID? = nil,
        sessionID: UUID? = nil,
        status: Session.Status = .completed,
        issueStatus: String = "active",
        includeShot: Bool = true
    ) -> SessionMetadata {
        let targetPropertyID = propertyID ?? self.propertyID
        let targetSessionID = sessionID ?? self.sessionID
        let shot = ShotMetadata(
            shotID: shotID,
            propertyID: targetPropertyID,
            sessionID: targetSessionID,
            createdAt: Date(timeIntervalSinceReferenceDate: 10_100),
            updatedAt: Date(timeIntervalSinceReferenceDate: 10_200),
            building: "A",
            elevation: "North",
            detailType: "Door",
            angleIndex: 1,
            priority: "High",
            shotKey: "a|north|door|1",
            isGuided: false,
            isFlagged: true,
            issueID: issueID,
            issueStatus: issueStatus,
            captureKind: "captured",
            firstCaptureKind: "captured",
            noteText: "Door trim gap",
            noteCategory: nil,
            originalFilename: "door.jpg",
            originalRelativePath: "Originals/door.jpg",
            originalByteSize: 12,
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
            issueStatus: issueStatus,
            currentReason: "Door trim gap",
            firstSeenAt: Date(timeIntervalSinceReferenceDate: 10_100),
            lastSeenAt: Date(timeIntervalSinceReferenceDate: 10_250),
            lastCaptureSessionId: targetSessionID,
            detailNote: "Flagged observation should replay",
            shotKey: "a|north|door|1"
        )
        return SessionMetadata(
            schemaVersion: 1,
            propertyID: targetPropertyID,
            sessionID: targetSessionID,
            orgID: orgID ?? self.orgID,
            propertyNameAtCapture: "Replay Property",
            propertyNameAtExport: "Replay Property",
            startedAt: Date(timeIntervalSinceReferenceDate: 10_000),
            endedAt: Date(timeIntervalSinceReferenceDate: 10_600),
            status: status,
            isBaselineSession: false,
            exportedAt: nil,
            isSealed: true,
            appVersion: "test",
            deviceModel: "test",
            osVersion: "test",
            shots: includeShot ? [shot] : [],
            issues: [issue]
        )
    }

    private func remoteProperties(orgID: UUID? = nil) -> [AppState.CanonicalReadRemotePropertyRow] {
        [
            AppState.CanonicalReadRemotePropertyRow(
                id: propertyID,
                orgID: orgID ?? self.orgID,
                updatedAt: Date(timeIntervalSinceReferenceDate: 10_500),
                revision: 1,
                deletedAt: nil
            )
        ]
    }

    private func remoteSessions(
        orgID: UUID? = nil,
        propertyID: UUID? = nil,
        sessionID: UUID? = nil,
        status: String = "completed",
        updatedAt: Date? = Date(timeIntervalSinceReferenceDate: 10_600)
    ) -> [AppState.CanonicalReadRemoteSessionRow] {
        [
            AppState.CanonicalReadRemoteSessionRow(
                id: sessionID ?? self.sessionID,
                orgID: orgID ?? self.orgID,
                propertyID: propertyID ?? self.propertyID,
                status: status,
                updatedAt: updatedAt,
                revision: 1,
                deletedAt: nil
            )
        ]
    }

    private func replayPlan(
        metadata: SessionMetadata? = nil,
        remoteObservations: [AppState.CanonicalReadRemoteObservationRow] = []
    ) -> AppState.NormalizedObservationReplayPlan {
        AppState.makeNormalizedObservationReplayPlan(
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            metadata: metadata ?? self.metadata(),
            remoteProperties: remoteProperties(),
            remoteSessions: remoteSessions(),
            remoteObservations: remoteObservations,
            updatedBy: UUID(uuidString: "66666666-6666-6666-6666-666666666666")!
        )
    }

    private func lineagePlan(
        metadata: SessionMetadata? = nil,
        remoteObservations: [AppState.CanonicalReadRemoteObservationRow] = [],
        remoteObservationUpdates: [AppState.CanonicalReadRemoteObservationUpdateRow] = []
    ) -> AppState.NormalizedObservationLineageReplayPlan {
        AppState.makeNormalizedObservationLineageReplayPlan(
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            metadata: metadata ?? self.metadata(),
            remoteProperties: remoteProperties(),
            remoteSessions: remoteSessions(),
            remoteObservations: remoteObservations,
            remoteObservationUpdates: remoteObservationUpdates,
            updatedBy: UUID(uuidString: "66666666-6666-6666-6666-666666666666")!
        )
    }

    private func lineageRows(
        metadata: SessionMetadata? = nil
    ) -> (observations: [AppState.NormalizedObservationReplayRow], updates: [AppState.NormalizedObservationUpdateReplayRow]) {
        AppState.normalizedObservationLineageReplayRows(
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            metadata: metadata ?? self.metadata(),
            updatedBy: UUID(uuidString: "66666666-6666-6666-6666-666666666666")!
        )
    }

    private func remoteObservationUpdate(
        from row: AppState.NormalizedObservationUpdateReplayRow,
        id: UUID? = nil,
        orgID: UUID? = nil,
        propertyID: UUID? = nil,
        observationID: UUID? = nil,
        sessionID: UUID? = nil,
        shotID: UUID?? = nil,
        updateType: String? = nil,
        status: String? = nil,
        updatedAt: Date? = nil,
        deletedAt: Date? = nil
    ) -> AppState.CanonicalReadRemoteObservationUpdateRow {
        AppState.CanonicalReadRemoteObservationUpdateRow(
            id: id ?? row.id,
            orgID: orgID ?? row.orgID,
            propertyID: propertyID ?? row.propertyID,
            observationID: observationID ?? row.observationID,
            sessionID: sessionID ?? row.sessionID,
            shotID: shotID ?? row.shotID,
            updateType: updateType ?? row.updateType,
            status: status ?? row.status,
            updatedAt: updatedAt ?? row.updatedAt,
            deletedAt: deletedAt
        )
    }

    private func canonicalLocalSnapshot(
        shotCount: Int = 1,
        issueObservationCount: Int = 1,
        updatedAt: Date? = Date(timeIntervalSinceReferenceDate: 10_600)
    ) -> AppState.CanonicalReadLocalSnapshot {
        AppState.CanonicalReadLocalSnapshot(
            propertyID: propertyID,
            orgID: orgID,
            sessionID: sessionID,
            sessionPropertyID: propertyID,
            sessionStatus: "completed",
            shotCount: shotCount,
            issueObservationCount: issueObservationCount,
            guidedCount: 0,
            updatedAt: updatedAt,
            localKnownStateSource: "verified_snapshot_payload",
            localPropertyFound: true,
            localSessionFound: true
        )
    }

    private func canonicalRemoteObservation(
        id: UUID? = nil,
        orgID: UUID? = nil,
        propertyID: UUID? = nil,
        sessionID: UUID? = nil
    ) -> AppState.CanonicalReadRemoteObservationRow {
        AppState.CanonicalReadRemoteObservationRow(
            id: id ?? issueID,
            orgID: orgID ?? self.orgID,
            propertyID: propertyID ?? self.propertyID,
            sessionID: sessionID ?? self.sessionID,
            status: "active",
            updatedAt: Date(timeIntervalSinceReferenceDate: 10_250),
            deletedAt: nil
        )
    }

    private func canonicalRemoteObservationUpdate(
        id: UUID? = nil,
        orgID: UUID? = nil,
        propertyID: UUID? = nil,
        observationID: UUID? = nil,
        sessionID: UUID? = nil,
        shotID: UUID?? = nil,
        updateType: String = "created",
        status: String = "active",
        updatedAt: Date? = Date(timeIntervalSinceReferenceDate: 10_250)
    ) -> AppState.CanonicalReadRemoteObservationUpdateRow {
        AppState.CanonicalReadRemoteObservationUpdateRow(
            id: id ?? UUID(),
            orgID: orgID ?? self.orgID,
            propertyID: propertyID ?? self.propertyID,
            observationID: observationID ?? issueID,
            sessionID: sessionID ?? self.sessionID,
            shotID: shotID ?? self.shotID,
            updateType: updateType,
            status: status,
            updatedAt: updatedAt,
            deletedAt: nil
        )
    }

    private func canonicalRemoteSnapshotWithObservationUpdates(
        observations: [AppState.CanonicalReadRemoteObservationRow],
        updates: [AppState.CanonicalReadRemoteObservationUpdateRow],
        shots: [AppState.CanonicalReadRemoteShotRow]? = nil,
        sessionStatus: String = "completed"
    ) -> AppState.CanonicalReadRemoteSnapshot {
        AppState.CanonicalReadRemoteSnapshot(
            properties: remoteProperties(),
            sessions: remoteSessions(status: sessionStatus),
            shots: shots ?? [AppState.CanonicalReadRemoteShotRow(id: shotID, sessionID: sessionID, deletedAt: nil)],
            observations: observations,
            observationUpdates: updates
        )
    }

    private func executeInsertOnlyReplay(
        plan: AppState.NormalizedObservationReplayPlan,
        startingRows: [AppState.CanonicalReadRemoteObservationRow]
    ) async -> (
        result: AppState.NormalizedBackfillEntityResult,
        remoteRows: [AppState.CanonicalReadRemoteObservationRow]
    ) {
        var remoteRows = startingRows
        let result = await AppState.executeNormalizedObservationReplayInsertOnlyTestOnly(
            plan: plan,
            targetClassification: .approvedStaging
        ) { rows in
            var insertedCount = 0
            var duplicateSkippedCount = 0
            var failedCount = 0
            var message = "observation_rows_inserted"

            for row in rows {
                if remoteRows.contains(where: { $0.id == row.id }) {
                    switch AppState.normalizedObservationInsertDuplicateResolution(
                        row: row,
                        remoteObservations: remoteRows
                    ) {
                    case .idempotentExisting:
                        duplicateSkippedCount += 1
                        message = "observation_duplicate_exact_scope_idempotent"
                    case .newerRemotePreserved:
                        duplicateSkippedCount += 1
                        message = "newer_remote_observations_preserved"
                    case .softDeletedPreserved:
                        duplicateSkippedCount += 1
                        message = "soft_deleted_remote_observations_preserved"
                    case .conflict(let reason):
                        failedCount += 1
                        message = reason
                    case .unavailable:
                        failedCount += 1
                        message = "remote_observation_duplicate_confirmation_missing"
                    }
                    continue
                }

                remoteRows.append(
                    AppState.CanonicalReadRemoteObservationRow(
                        id: row.id,
                        orgID: row.orgID,
                        propertyID: row.propertyID,
                        sessionID: row.sessionID,
                        updatedAt: row.updatedAt,
                        deletedAt: nil
                    )
                )
                insertedCount += 1
            }

            return AppState.NormalizedObservationReplayWriteSummary(
                insertedCount: insertedCount,
                duplicateSkippedCount: duplicateSkippedCount,
                failedCount: failedCount,
                message: message
            )
        }
        return (result, remoteRows)
    }

    @MainActor
    func testSelectedSessionReplayActionWithoutPackageValidationEvidenceBlocks() async throws {
        let fixture = try makeAppFixture(environment: selectedSessionReplayEnvironment)
        defer { tearDownAppFixture(fixture) }
        configureSelectedSessionReplayFixture(fixture)
        var replayCalled = false

        let result = await fixture.appState.replayFlaggedObservationShadowWritesForSelectedSession(
            productionValidationEvidence: nil,
            replayOperation: { _, _ in
                replayCalled = true
                return AppState.NormalizedBackfillEntityResult(
                    kind: .observation,
                    attemptedCount: 1,
                    upsertedCount: 1,
                    skippedCount: 0,
                    failedCount: 0,
                    message: "unexpected"
                )
            }
        )

        let diagnostics = fixture.appState._debugLocalDiagnosticsForTests().sessionSnapshotUpload
        XCTAssertFalse(result.allowed)
        XCTAssertEqual(result.blockedReason, "package_validation_evidence_required")
        XCTAssertFalse(replayCalled)
        XCTAssertEqual(diagnostics.lastNormalizedBackfillExecutedEntityCount, 0)
        XCTAssertEqual(diagnostics.lastNormalizedBackfillBlockedReason, "package_validation_evidence_required")
    }

    @MainActor
    func testSelectedSessionReplayActionWrongSelectedScopeBlocks() async throws {
        let fixture = try makeAppFixture(environment: selectedSessionReplayEnvironment)
        defer { tearDownAppFixture(fixture) }
        configureSelectedSessionReplayFixture(fixture)
        let wrongScope = AppState.ProductionCohortApprovalScope(
            orgID: orgID,
            propertyID: propertyID,
            sessionID: UUID(uuidString: "99999999-9999-9999-9999-999999999999")!
        )
        var replayCalled = false

        let result = await fixture.appState.replayFlaggedObservationShadowWritesForSelectedSession(
            productionValidationEvidence: passingPackageValidationReport(scope: wrongScope),
            replayOperation: { _, _ in
                replayCalled = true
                return AppState.NormalizedBackfillEntityResult(
                    kind: .observation,
                    attemptedCount: 1,
                    upsertedCount: 1,
                    skippedCount: 0,
                    failedCount: 0,
                    message: "unexpected"
                )
            }
        )

        XCTAssertFalse(result.allowed)
        XCTAssertEqual(result.blockedReason, "package_validation_selected_scope_mismatch")
        XCTAssertFalse(replayCalled)
    }

    @MainActor
    func testSelectedSessionReplayActionInvokesReplayExactlyForSelectedScope() async throws {
        let fixture = try makeAppFixture(environment: selectedSessionReplayEnvironment)
        defer { tearDownAppFixture(fixture) }
        configureSelectedSessionReplayFixture(fixture)
        var requestedPropertyID: UUID?
        var requestedSessionID: UUID?

        let result = await fixture.appState.replayFlaggedObservationShadowWritesForSelectedSession(
            productionValidationEvidence: passingPackageValidationReport(),
            replayOperation: { propertyID, sessionID in
                requestedPropertyID = propertyID
                requestedSessionID = sessionID
                return AppState.NormalizedBackfillEntityResult(
                    kind: .observation,
                    attemptedCount: 1,
                    upsertedCount: 1,
                    skippedCount: 0,
                    failedCount: 0,
                    message: "observation_rows_inserted"
                )
            }
        )

        XCTAssertTrue(result.allowed)
        XCTAssertEqual(result.orgID, orgID)
        XCTAssertEqual(result.propertyID, propertyID)
        XCTAssertEqual(result.sessionID, sessionID)
        XCTAssertEqual(requestedPropertyID, propertyID)
        XCTAssertEqual(requestedSessionID, sessionID)
        XCTAssertEqual(result.replayResult?.upsertedCount, 1)
    }

    @MainActor
    func testSelectedSessionReplayActionUpdatesDisplayedReplayDiagnostics() async throws {
        let fixture = try makeAppFixture(environment: selectedSessionReplayEnvironment)
        defer { tearDownAppFixture(fixture) }
        configureSelectedSessionReplayFixture(fixture)

        let result = await fixture.appState.replayFlaggedObservationShadowWritesForSelectedSession(
            productionValidationEvidence: passingPackageValidationReport(),
            replayOperation: { _, _ in
                AppState.NormalizedBackfillEntityResult(
                    kind: .observation,
                    attemptedCount: 1,
                    upsertedCount: 1,
                    skippedCount: 0,
                    failedCount: 0,
                    message: "observation_rows_inserted"
                )
            }
        )

        let diagnostics = fixture.appState._debugLocalDiagnosticsForTests().sessionSnapshotUpload
        XCTAssertTrue(result.allowed)
        XCTAssertEqual(diagnostics.lastNormalizedBackfillPlannedObservationUpserts, 1)
        XCTAssertEqual(diagnostics.lastNormalizedBackfillExecutedEntityCount, 1)
        XCTAssertEqual(diagnostics.lastNormalizedBackfillSkippedEntityCount, 0)
        XCTAssertEqual(diagnostics.lastNormalizedBackfillRemoteNewerConflictCount, 0)
        XCTAssertEqual(diagnostics.lastNormalizedBackfillBlockedReason, "none")
        XCTAssertTrue(diagnostics.lastNormalizedBackfillEligible)
    }

    @MainActor
    func testSelectedSessionReplayActionPreservesMixedInsertAndRemoteNewerCounters() async throws {
        let fixture = try makeAppFixture(environment: selectedSessionReplayEnvironment)
        defer { tearDownAppFixture(fixture) }
        configureSelectedSessionReplayFixture(fixture)

        let result = await fixture.appState.replayFlaggedObservationShadowWritesForSelectedSession(
            productionValidationEvidence: passingPackageValidationReport(),
            replayOperation: { _, _ in
                AppState.NormalizedBackfillEntityResult(
                    kind: .observation,
                    attemptedCount: 2,
                    upsertedCount: 1,
                    skippedCount: 1,
                    failedCount: 0,
                    remoteNewerConflictCount: 1,
                    message: "observation_rows_inserted"
                )
            },
            diagnosticsAfterReplayOperation: {
                self.canonicalDiagnostics(
                    remoteObservationCount: 1,
                    result: .remoteMatchesLocal,
                    recommendation: "remote_candidate_after_replay_validation",
                    countParity: true
                )
            }
        )

        let diagnostics = fixture.appState._debugLocalDiagnosticsForTests().sessionSnapshotUpload
        XCTAssertTrue(result.allowed)
        XCTAssertEqual(result.replayResult?.upsertedCount, 1)
        XCTAssertEqual(result.replayResult?.skippedCount, 1)
        XCTAssertEqual(result.replayResult?.remoteNewerConflictCount, 1)
        XCTAssertEqual(diagnostics.lastNormalizedBackfillExecutedEntityCount, 1)
        XCTAssertEqual(diagnostics.lastNormalizedBackfillSkippedEntityCount, 1)
        XCTAssertEqual(diagnostics.lastNormalizedBackfillRemoteNewerConflictCount, 1)
        XCTAssertEqual(diagnostics.lastNormalizedBackfillBlockedReason, "none")
    }

    @MainActor
    func testSelectedSessionReplayActionPostReplayDiagnosticsStayPinnedAfterSelectionChanges() async throws {
        var requestedOrgID: UUID?
        var requestedPropertyID: UUID?
        var requestedSessionID: UUID?
        let fixture = try makeAppFixture(
            environment: selectedSessionReplayEnvironment,
            canonicalReadRemoteSnapshotFetchOverride: { orgID, propertyID, sessionID in
                requestedOrgID = orgID
                requestedPropertyID = propertyID
                requestedSessionID = sessionID
                return self.canonicalRemoteSnapshot(
                    propertyID: propertyID ?? self.propertyID,
                    sessionID: sessionID ?? self.sessionID,
                    observationCount: 1
                )
            }
        )
        defer { tearDownAppFixture(fixture) }
        configureSelectedSessionReplayFixture(fixture)
        var wrongSelectedPropertyID: UUID?
        var wrongSelectedSessionID: UUID?

        let result = await fixture.appState.replayFlaggedObservationShadowWritesForSelectedSession(
            productionValidationEvidence: passingPackageValidationReport(),
            replayOperation: { _, _ in
                await MainActor.run {
                    let wrongScope = self.selectDifferentSessionDuringReplay(fixture)
                    wrongSelectedPropertyID = wrongScope.propertyID
                    wrongSelectedSessionID = wrongScope.sessionID
                }
                return AppState.NormalizedBackfillEntityResult(
                    kind: .observation,
                    attemptedCount: 1,
                    upsertedCount: 1,
                    skippedCount: 0,
                    failedCount: 0,
                    message: "observation_rows_inserted"
                )
            }
        )

        let diagnostics = fixture.appState._debugLocalDiagnosticsForTests().sessionSnapshotUpload
        XCTAssertTrue(result.allowed)
        XCTAssertEqual(result.diagnosticsAfterReplay?.propertyID, propertyID)
        XCTAssertEqual(result.diagnosticsAfterReplay?.sessionID, sessionID)
        XCTAssertEqual(requestedOrgID, orgID)
        XCTAssertEqual(requestedPropertyID, propertyID)
        XCTAssertEqual(requestedSessionID, sessionID)
        XCTAssertNotEqual(requestedPropertyID, wrongSelectedPropertyID)
        XCTAssertNotEqual(requestedSessionID, wrongSelectedSessionID)
        XCTAssertEqual(diagnostics.lastCanonicalReadDiagnosticsPropertyID, propertyID)
        XCTAssertEqual(diagnostics.lastCanonicalReadDiagnosticsSessionID, sessionID)
        XCTAssertEqual(diagnostics.lastNormalizedBackfillExecutedEntityCount, 1)
        XCTAssertEqual(diagnostics.lastNormalizedBackfillSkippedEntityCount, 0)
    }

    @MainActor
    func testSelectedSessionReplayActionSuccessfulReplayRefreshesDiagnosticsAndClearsMissingRemoteChildren() async throws {
        let fixture = try makeAppFixture(environment: selectedSessionReplayEnvironment)
        defer { tearDownAppFixture(fixture) }
        configureSelectedSessionReplayFixture(fixture)
        let afterReplayDiagnostics = canonicalDiagnostics(
            remoteObservationCount: 1,
            result: .remoteMatchesLocal,
            recommendation: "remote_candidate_after_replay_validation",
            countParity: true
        )
        var diagnosticsRefreshCalled = false

        let result = await fixture.appState.replayFlaggedObservationShadowWritesForSelectedSession(
            productionValidationEvidence: passingPackageValidationReport(),
            replayOperation: { _, _ in
                AppState.NormalizedBackfillEntityResult(
                    kind: .observation,
                    attemptedCount: 1,
                    upsertedCount: 1,
                    skippedCount: 0,
                    failedCount: 0,
                    message: "observation_rows_inserted"
                )
            },
            diagnosticsAfterReplayOperation: {
                diagnosticsRefreshCalled = true
                return afterReplayDiagnostics
            }
        )

        let diagnostics = fixture.appState._debugLocalDiagnosticsForTests().sessionSnapshotUpload
        XCTAssertTrue(result.allowed)
        XCTAssertTrue(diagnosticsRefreshCalled)
        XCTAssertEqual(result.diagnosticsAfterReplay?.remoteIssueObservationCount, 1)
        XCTAssertEqual(diagnostics.lastCanonicalReadDiagnosticsRemoteIssueObservationCount, 1)
        XCTAssertEqual(diagnostics.lastMissingChildCount, 0)
        XCTAssertFalse(diagnostics.lastNormalizedParityGapTaxonomy.contains(AppState.NormalizedParityGap.missingRemoteChildren.rawValue))
        XCTAssertEqual(diagnostics.lastMissingRemoteEntityClassification, "none_detected")
    }

    @MainActor
    func testSelectedSessionReplayActionDoesNotActivateSwitchReadsOrEnableBroadReads() async throws {
        let fixture = try makeAppFixture(environment: selectedSessionReplayEnvironment)
        defer { tearDownAppFixture(fixture) }
        configureSelectedSessionReplayFixture(fixture)

        let result = await fixture.appState.replayFlaggedObservationShadowWritesForSelectedSession(
            productionValidationEvidence: passingPackageValidationReport(),
            replayOperation: { _, _ in
                AppState.NormalizedBackfillEntityResult(
                    kind: .observation,
                    attemptedCount: 1,
                    upsertedCount: 1,
                    skippedCount: 0,
                    failedCount: 0,
                    message: "observation_rows_inserted"
                )
            }
        )

        let diagnostics = fixture.appState._debugLocalDiagnosticsForTests().sessionSnapshotUpload
        XCTAssertTrue(result.allowed)
        XCTAssertEqual(result.replayResult?.upsertedCount, 1)
        XCTAssertFalse(fixture.appState.backendFeatureFlags.supabaseReadEnabled)
        XCTAssertFalse(diagnostics.lastCanonicalReadCandidateProductionWideEnabled)
        XCTAssertEqual(diagnostics.lastCanonicalCandidateActivationActiveSource, "local")
        XCTAssertNotEqual(diagnostics.lastCanonicalCandidateActivationActiveSource, "canonical_candidate")
        XCTAssertTrue(diagnostics.lastCanonicalReadsRemainBlocked)
        XCTAssertTrue(diagnostics.lastNormalizedBackfillProductionBlocked)
        XCTAssertTrue(diagnostics.lastCanonicalCandidateActivationProductionBlocked)
    }

    @MainActor
    func testSelectedSessionLifecycleReplayWithoutPackageValidationEvidenceBlocks() async throws {
        let fixture = try makeAppFixture(environment: selectedSessionReplayEnvironment)
        defer { tearDownAppFixture(fixture) }
        configureSelectedSessionReplayFixture(fixture)
        var replayCalled = false

        let result = await fixture.appState.replaySelectedSessionLifecycleShadowWriteForSelectedSession(
            productionValidationEvidence: nil,
            replayOperation: { _, _, _ in
                replayCalled = true
                return AppState.NormalizedBackfillEntityResult(
                    kind: .session,
                    attemptedCount: 1,
                    upsertedCount: 1,
                    skippedCount: 0,
                    failedCount: 0,
                    message: "unexpected"
                )
            }
        )

        let diagnostics = fixture.appState._debugLocalDiagnosticsForTests().sessionSnapshotUpload
        XCTAssertFalse(result.allowed)
        XCTAssertEqual(result.blockedReason, "package_validation_evidence_required")
        XCTAssertFalse(replayCalled)
        XCTAssertEqual(diagnostics.lastNormalizedBackfillPlannedSessionUpserts, 0)
        XCTAssertEqual(diagnostics.lastNormalizedBackfillExecutedEntityCount, 0)
    }

    @MainActor
    func testSelectedSessionLifecycleReplayWrongSelectedScopeBlocks() async throws {
        let fixture = try makeAppFixture(environment: selectedSessionReplayEnvironment)
        defer { tearDownAppFixture(fixture) }
        configureSelectedSessionReplayFixture(fixture)
        let wrongScope = AppState.ProductionCohortApprovalScope(
            orgID: orgID,
            propertyID: propertyID,
            sessionID: UUID(uuidString: "99999999-9999-9999-9999-999999999999")!
        )
        var replayCalled = false

        let result = await fixture.appState.replaySelectedSessionLifecycleShadowWriteForSelectedSession(
            productionValidationEvidence: passingPackageValidationReport(scope: wrongScope),
            replayOperation: { _, _, _ in
                replayCalled = true
                return AppState.NormalizedBackfillEntityResult(
                    kind: .session,
                    attemptedCount: 1,
                    upsertedCount: 1,
                    skippedCount: 0,
                    failedCount: 0,
                    message: "unexpected"
                )
            }
        )

        XCTAssertFalse(result.allowed)
        XCTAssertEqual(result.blockedReason, "package_validation_selected_scope_mismatch")
        XCTAssertFalse(replayCalled)
    }

    func testSelectedSessionLifecycleReplayUpdatesDraftToCompletedForExactSession() async {
        let plan = AppState.makeNormalizedSessionLifecycleReplayPlan(
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            metadata: metadata(),
            localSession: completedLocalSession(),
            remoteSession: remoteLifecycleSession(status: "draft")
        )
        var updatedRow: AppState.NormalizedSessionLifecycleReplayRow?

        let result = await AppState.executeNormalizedSessionLifecycleReplayTestOnly(
            plan: plan,
            targetClassification: .approvedProductionValidation
        ) { row in
            updatedRow = row
            return AppState.NormalizedSessionLifecycleReplayWriteSummary(
                updatedCount: 1,
                message: "session_lifecycle_replayed"
            )
        }

        XCTAssertTrue(plan.allowed)
        XCTAssertEqual(plan.rowToUpdate?.orgID, orgID)
        XCTAssertEqual(plan.rowToUpdate?.propertyID, propertyID)
        XCTAssertEqual(plan.rowToUpdate?.sessionID, sessionID)
        XCTAssertEqual(plan.rowToUpdate?.status, Session.Status.completed.rawValue)
        XCTAssertEqual(result.upsertedCount, 1)
        XCTAssertEqual(result.skippedCount, 0)
        XCTAssertEqual(result.remoteNewerConflictCount, 0)
        XCTAssertEqual(updatedRow?.sessionID, sessionID)
    }

    func testSelectedSessionLifecycleReplayPinnedDiagnosticsCompletedVsDraftForcesUpdate() async {
        let staleDraftMetadata = metadata(status: .draft)
        let pinnedDiagnostics = canonicalDiagnostics(
            remoteObservationCount: 1,
            result: .divergentConflict,
            recommendation: "local_first_block_canonical_read",
            countParity: true,
            statusParity: false,
            localStatus: Session.Status.completed.rawValue,
            remoteStatus: Session.Status.draft.rawValue
        )
        let plan = AppState.makeNormalizedSessionLifecycleReplayPlan(
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            metadata: staleDraftMetadata,
            localSession: completedLocalSession(),
            remoteSession: remoteLifecycleSession(
                status: Session.Status.draft.rawValue,
                completedAt: staleDraftMetadata.endedAt,
                exportedAt: staleDraftMetadata.exportedAt,
                firstDeliveredAt: staleDraftMetadata.firstDeliveredAt
            ),
            pinnedDiagnostics: pinnedDiagnostics
        )
        var updatedRow: AppState.NormalizedSessionLifecycleReplayRow?

        let result = await AppState.executeNormalizedSessionLifecycleReplayTestOnly(
            plan: plan,
            targetClassification: .approvedProductionValidation
        ) { row in
            updatedRow = row
            return AppState.NormalizedSessionLifecycleReplayWriteSummary(
                updatedCount: 1,
                message: "session_lifecycle_replayed"
            )
        }

        XCTAssertTrue(plan.allowed)
        XCTAssertNotNil(plan.rowToUpdate)
        XCTAssertEqual(plan.idempotentSkippedCount, 0)
        XCTAssertEqual(plan.rowToUpdate?.status, Session.Status.completed.rawValue)
        XCTAssertEqual(plan.rowToUpdate?.pinnedRemoteStatusEvidence, Session.Status.draft.rawValue)
        XCTAssertEqual(result.upsertedCount, 1)
        XCTAssertEqual(result.skippedCount, 0)
        XCTAssertEqual(updatedRow?.propertyID, propertyID)
        XCTAssertEqual(updatedRow?.sessionID, sessionID)
    }

    func testSelectedSessionLifecycleReplayPrefersLiveCompletedStatusOverStaleDraftMetadata() async {
        let staleDraftMetadata = metadata(status: .draft)
        let liveCompletedSession = completedLocalSession()
        let local = AppState.CanonicalReadLocalSnapshot(
            propertyID: propertyID,
            orgID: orgID,
            sessionID: sessionID,
            sessionPropertyID: propertyID,
            sessionStatus: liveCompletedSession.status.rawValue,
            shotCount: staleDraftMetadata.shots.count,
            issueObservationCount: staleDraftMetadata.issues.count,
            guidedCount: staleDraftMetadata.guidedShots.count,
            updatedAt: staleDraftMetadata.endedAt,
            localKnownStateSource: "session.completed_at",
            localPropertyFound: true,
            localSessionFound: true
        )
        let remote = AppState.CanonicalReadRemoteSnapshot(
            properties: remoteProperties(),
            sessions: remoteSessions(status: Session.Status.draft.rawValue),
            shots: [AppState.CanonicalReadRemoteShotRow(id: shotID, sessionID: sessionID, deletedAt: nil)],
            observations: [
                AppState.CanonicalReadRemoteObservationRow(
                    id: issueID,
                    orgID: orgID,
                    propertyID: propertyID,
                    sessionID: sessionID,
                    updatedAt: Date(timeIntervalSinceReferenceDate: 10_250),
                    deletedAt: nil
                )
            ]
        )
        let diagnostics = AppState.makeCanonicalReadDiagnostics(
            checkedAt: Date(timeIntervalSinceReferenceDate: 10_700),
            activeOrganizationID: orgID,
            local: local,
            remote: remote
        )
        let plan = AppState.makeNormalizedSessionLifecycleReplayPlan(
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            metadata: staleDraftMetadata,
            localSession: liveCompletedSession,
            remoteSession: remoteLifecycleSession(
                status: Session.Status.draft.rawValue,
                completedAt: staleDraftMetadata.endedAt,
                exportedAt: staleDraftMetadata.exportedAt,
                firstDeliveredAt: staleDraftMetadata.firstDeliveredAt
            ),
            pinnedDiagnostics: diagnostics
        )
        var updatedRow: AppState.NormalizedSessionLifecycleReplayRow?

        let result = await AppState.executeNormalizedSessionLifecycleReplayTestOnly(
            plan: plan,
            targetClassification: .approvedProductionValidation
        ) { row in
            updatedRow = row
            return AppState.NormalizedSessionLifecycleReplayWriteSummary(
                updatedCount: 1,
                message: "session_lifecycle_replayed"
            )
        }

        XCTAssertEqual(diagnostics.localSessionStatus, Session.Status.completed.rawValue)
        XCTAssertEqual(diagnostics.remoteSessionStatus, Session.Status.draft.rawValue)
        XCTAssertEqual(diagnostics.statusParity, false)
        XCTAssertTrue(plan.allowed)
        XCTAssertNotNil(plan.rowToUpdate)
        XCTAssertEqual(plan.idempotentSkippedCount, 0)
        XCTAssertEqual(plan.rowToUpdate?.status, Session.Status.completed.rawValue)
        XCTAssertEqual(result.upsertedCount, 1)
        XCTAssertEqual(result.skippedCount, 0)
        XCTAssertEqual(updatedRow?.propertyID, propertyID)
        XCTAssertEqual(updatedRow?.sessionID, sessionID)
        XCTAssertEqual(updatedRow?.status, Session.Status.completed.rawValue)
    }

    func testSelectedSessionLifecycleReplayWrongOrgPropertyOrSessionBlocks() {
        let wrongOrgPlan = AppState.makeNormalizedSessionLifecycleReplayPlan(
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            metadata: metadata(),
            localSession: completedLocalSession(),
            remoteSession: remoteLifecycleSession(orgID: UUID())
        )
        let wrongPropertyPlan = AppState.makeNormalizedSessionLifecycleReplayPlan(
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            metadata: metadata(),
            localSession: completedLocalSession(),
            remoteSession: remoteLifecycleSession(propertyID: UUID())
        )
        let wrongSessionPlan = AppState.makeNormalizedSessionLifecycleReplayPlan(
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            metadata: metadata(),
            localSession: completedLocalSession(),
            remoteSession: remoteLifecycleSession(sessionID: UUID())
        )

        XCTAssertFalse(wrongOrgPlan.allowed)
        XCTAssertFalse(wrongPropertyPlan.allowed)
        XCTAssertFalse(wrongSessionPlan.allowed)
        XCTAssertEqual(wrongOrgPlan.blockedReason, "remote_session_scope_mismatch")
        XCTAssertEqual(wrongPropertyPlan.blockedReason, "remote_session_scope_mismatch")
        XCTAssertEqual(wrongSessionPlan.blockedReason, "remote_session_scope_mismatch")
    }

    func testSelectedSessionLifecycleReplayAllowsStaleRemoteDraftCorrectionWhenDiagnosticsAreClean() async {
        let pinnedDiagnostics = canonicalDiagnostics(
            remoteObservationCount: 1,
            result: .divergentConflict,
            recommendation: "local_first_block_canonical_read",
            countParity: true,
            statusParity: false,
            localStatus: Session.Status.completed.rawValue,
            remoteStatus: Session.Status.draft.rawValue
        )
        let plan = AppState.makeNormalizedSessionLifecycleReplayPlan(
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            metadata: metadata(),
            localSession: completedLocalSession(),
            remoteSession: remoteLifecycleSession(
                status: Session.Status.draft.rawValue,
                updatedAt: Date(timeIntervalSinceReferenceDate: 11_000)
            ),
            pinnedDiagnostics: pinnedDiagnostics
        )
        var updatedRow: AppState.NormalizedSessionLifecycleReplayRow?

        let result = await AppState.executeNormalizedSessionLifecycleReplayTestOnly(
            plan: plan,
            targetClassification: .approvedProductionValidation
        ) { row in
            updatedRow = row
            return AppState.NormalizedSessionLifecycleReplayWriteSummary(
                updatedCount: 1,
                message: row.allowsStaleRemoteDraftLifecycleCorrection
                    ? "stale_remote_draft_lifecycle_corrected"
                    : "session_lifecycle_replayed"
            )
        }

        XCTAssertTrue(plan.allowed)
        XCTAssertNotNil(plan.rowToUpdate)
        XCTAssertEqual(plan.remoteNewerSkippedCount, 0)
        XCTAssertEqual(plan.rowToUpdate?.status, Session.Status.completed.rawValue)
        XCTAssertEqual(plan.rowToUpdate?.pinnedRemoteStatusEvidence, Session.Status.draft.rawValue)
        XCTAssertEqual(plan.rowToUpdate?.allowsStaleRemoteDraftLifecycleCorrection, true)
        XCTAssertEqual(updatedRow?.sessionID, sessionID)
        XCTAssertEqual(result.upsertedCount, 1)
        XCTAssertEqual(result.skippedCount, 0)
        XCTAssertEqual(result.remoteNewerConflictCount, 0)
        XCTAssertEqual(result.message, "stale_remote_draft_lifecycle_corrected")
    }

    func testSelectedSessionLifecycleReplayPreservesOtherNewerRemoteStatuses() async {
        let pinnedDiagnostics = canonicalDiagnostics(
            remoteObservationCount: 1,
            result: .divergentConflict,
            recommendation: "local_first_block_canonical_read",
            countParity: true,
            statusParity: false,
            localStatus: Session.Status.completed.rawValue,
            remoteStatus: "in_progress"
        )
        let plan = AppState.makeNormalizedSessionLifecycleReplayPlan(
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            metadata: metadata(),
            localSession: completedLocalSession(),
            remoteSession: remoteLifecycleSession(
                status: "in_progress",
                updatedAt: Date(timeIntervalSinceReferenceDate: 11_000)
            ),
            pinnedDiagnostics: pinnedDiagnostics
        )
        var updateCalled = false

        let result = await AppState.executeNormalizedSessionLifecycleReplayTestOnly(
            plan: plan,
            targetClassification: .approvedProductionValidation
        ) { _ in
            updateCalled = true
            return AppState.NormalizedSessionLifecycleReplayWriteSummary(
                updatedCount: 1,
                message: "session_lifecycle_replayed"
            )
        }

        XCTAssertTrue(plan.allowed)
        XCTAssertNil(plan.rowToUpdate)
        XCTAssertEqual(plan.remoteNewerSkippedCount, 1)
        XCTAssertFalse(updateCalled)
        XCTAssertEqual(result.upsertedCount, 0)
        XCTAssertEqual(result.skippedCount, 1)
        XCTAssertEqual(result.remoteNewerConflictCount, 1)
        XCTAssertEqual(result.message, "newer_remote_session_lifecycle_preserved")
    }

    func testSelectedSessionLifecycleReplayIsIdempotentWhenRemoteAlreadyMatches() async {
        let completedAt = Date(timeIntervalSinceReferenceDate: 10_600)
        let pinnedDiagnostics = canonicalDiagnostics(
            remoteObservationCount: 1,
            result: .remoteMatchesLocal,
            recommendation: "local_preferred_remote_verified",
            countParity: true,
            statusParity: true,
            localStatus: Session.Status.completed.rawValue,
            remoteStatus: Session.Status.completed.rawValue
        )
        let plan = AppState.makeNormalizedSessionLifecycleReplayPlan(
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            metadata: metadata(),
            localSession: completedLocalSession(),
            remoteSession: remoteLifecycleSession(
                status: "completed",
                completedAt: completedAt,
                isSealed: true
            ),
            pinnedDiagnostics: pinnedDiagnostics
        )
        var updateCalled = false

        let result = await AppState.executeNormalizedSessionLifecycleReplayTestOnly(
            plan: plan,
            targetClassification: .approvedProductionValidation
        ) { _ in
            updateCalled = true
            return AppState.NormalizedSessionLifecycleReplayWriteSummary(
                updatedCount: 1,
                message: "session_lifecycle_replayed"
            )
        }

        XCTAssertTrue(plan.allowed)
        XCTAssertNil(plan.rowToUpdate)
        XCTAssertFalse(updateCalled)
        XCTAssertEqual(result.upsertedCount, 0)
        XCTAssertEqual(result.skippedCount, 1)
        XCTAssertEqual(result.message, "session_lifecycle_already_current")
    }

    func testSelectedSessionLifecycleReplayWriteTimeNewerRemoteIsPreservedAndCounted() async {
        let plan = AppState.makeNormalizedSessionLifecycleReplayPlan(
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            metadata: metadata(),
            localSession: completedLocalSession(),
            remoteSession: remoteLifecycleSession(
                status: "draft",
                updatedAt: Date(timeIntervalSinceReferenceDate: 10_100)
            )
        )
        guard let row = plan.rowToUpdate else {
            XCTFail("Expected lifecycle replay row to be planned")
            return
        }
        var supabaseUpdateCalled = false

        let result = await AppState.executeNormalizedSessionLifecycleReplayTestOnly(
            plan: plan,
            targetClassification: .approvedProductionValidation
        ) { row in
            if let writePreflight = AppState.makeNormalizedSessionLifecycleReplayWritePreflightResult(
                row: row,
                latestRemoteSession: self.remoteLifecycleSession(
                    status: "draft",
                    updatedAt: Date(timeIntervalSinceReferenceDate: 11_000)
                )
            ) {
                return writePreflight
            }
            supabaseUpdateCalled = true
            return AppState.NormalizedSessionLifecycleReplayWriteSummary(
                updatedCount: 1,
                message: "session_lifecycle_replayed"
            )
        }

        XCTAssertEqual(row.sessionID, sessionID)
        XCTAssertFalse(supabaseUpdateCalled)
        XCTAssertEqual(result.upsertedCount, 0)
        XCTAssertEqual(result.skippedCount, 1)
        XCTAssertEqual(result.remoteNewerConflictCount, 1)
        XCTAssertEqual(result.failedCount, 0)
        XCTAssertEqual(result.message, "newer_remote_session_lifecycle_preserved")
    }

    func testSelectedSessionLifecycleReplayWriteTimeStillDraftAllowsStaleDraftCorrection() async {
        let pinnedDiagnostics = canonicalDiagnostics(
            remoteObservationCount: 1,
            result: .divergentConflict,
            recommendation: "local_first_block_canonical_read",
            countParity: true,
            statusParity: false,
            localStatus: Session.Status.completed.rawValue,
            remoteStatus: Session.Status.draft.rawValue
        )
        let plan = AppState.makeNormalizedSessionLifecycleReplayPlan(
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            metadata: metadata(),
            localSession: completedLocalSession(),
            remoteSession: remoteLifecycleSession(
                status: Session.Status.draft.rawValue,
                updatedAt: Date(timeIntervalSinceReferenceDate: 11_000)
            ),
            pinnedDiagnostics: pinnedDiagnostics
        )
        guard let row = plan.rowToUpdate else {
            XCTFail("Expected stale draft correction row to be planned")
            return
        }
        var supabaseUpdateCalled = false

        let result = await AppState.executeNormalizedSessionLifecycleReplayTestOnly(
            plan: plan,
            targetClassification: .approvedProductionValidation
        ) { row in
            if let writePreflight = AppState.makeNormalizedSessionLifecycleReplayWritePreflightResult(
                row: row,
                latestRemoteSession: self.remoteLifecycleSession(
                    status: Session.Status.draft.rawValue,
                    updatedAt: Date(timeIntervalSinceReferenceDate: 12_000)
                )
            ) {
                return writePreflight
            }
            supabaseUpdateCalled = true
            return AppState.NormalizedSessionLifecycleReplayWriteSummary(
                updatedCount: 1,
                message: "stale_remote_draft_lifecycle_corrected"
            )
        }

        XCTAssertTrue(row.allowsStaleRemoteDraftLifecycleCorrection)
        XCTAssertTrue(supabaseUpdateCalled)
        XCTAssertEqual(result.upsertedCount, 1)
        XCTAssertEqual(result.skippedCount, 0)
        XCTAssertEqual(result.remoteNewerConflictCount, 0)
        XCTAssertEqual(result.message, "stale_remote_draft_lifecycle_corrected")
    }

    func testSelectedSessionLifecycleReplayWriteTimeChangedFromDraftSkipsSafely() async {
        let pinnedDiagnostics = canonicalDiagnostics(
            remoteObservationCount: 1,
            result: .divergentConflict,
            recommendation: "local_first_block_canonical_read",
            countParity: true,
            statusParity: false,
            localStatus: Session.Status.completed.rawValue,
            remoteStatus: Session.Status.draft.rawValue
        )
        let plan = AppState.makeNormalizedSessionLifecycleReplayPlan(
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            metadata: metadata(),
            localSession: completedLocalSession(),
            remoteSession: remoteLifecycleSession(
                status: Session.Status.draft.rawValue,
                updatedAt: Date(timeIntervalSinceReferenceDate: 11_000)
            ),
            pinnedDiagnostics: pinnedDiagnostics
        )
        var supabaseUpdateCalled = false

        let result = await AppState.executeNormalizedSessionLifecycleReplayTestOnly(
            plan: plan,
            targetClassification: .approvedProductionValidation
        ) { row in
            if let writePreflight = AppState.makeNormalizedSessionLifecycleReplayWritePreflightResult(
                row: row,
                latestRemoteSession: self.remoteLifecycleSession(
                    status: Session.Status.completed.rawValue,
                    updatedAt: Date(timeIntervalSinceReferenceDate: 12_000)
                )
            ) {
                return writePreflight
            }
            supabaseUpdateCalled = true
            return AppState.NormalizedSessionLifecycleReplayWriteSummary(
                updatedCount: 1,
                message: "unexpected"
            )
        }

        XCTAssertEqual(plan.rowToUpdate?.allowsStaleRemoteDraftLifecycleCorrection, true)
        XCTAssertFalse(supabaseUpdateCalled)
        XCTAssertEqual(result.upsertedCount, 0)
        XCTAssertEqual(result.skippedCount, 1)
        XCTAssertEqual(result.remoteNewerConflictCount, 1)
        XCTAssertEqual(result.message, "remote_session_lifecycle_changed_before_replay")
    }

    func testSelectedSessionLifecycleReplayBlocksStaleDraftCorrectionWhenChildrenOrParentsAreUnclean() async {
        let childMismatchDiagnostics = canonicalDiagnostics(
            remoteObservationCount: 0,
            result: .divergentConflict,
            recommendation: "local_first_block_canonical_read",
            countParity: false,
            statusParity: false,
            localStatus: Session.Status.completed.rawValue,
            remoteStatus: Session.Status.draft.rawValue
        )
        let childMismatchPlan = AppState.makeNormalizedSessionLifecycleReplayPlan(
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            metadata: metadata(),
            localSession: completedLocalSession(),
            remoteSession: remoteLifecycleSession(
                status: Session.Status.draft.rawValue,
                updatedAt: Date(timeIntervalSinceReferenceDate: 11_000)
            ),
            pinnedDiagnostics: childMismatchDiagnostics
        )

        let parentMismatchDiagnostics = canonicalDiagnostics(
            remoteObservationCount: 1,
            result: .divergentConflict,
            recommendation: "local_first_block_canonical_read",
            countParity: true,
            statusParity: false,
            parentOrgConsistent: false,
            localStatus: Session.Status.completed.rawValue,
            remoteStatus: Session.Status.draft.rawValue
        )
        let parentMismatchPlan = AppState.makeNormalizedSessionLifecycleReplayPlan(
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            metadata: metadata(),
            localSession: completedLocalSession(),
            remoteSession: remoteLifecycleSession(
                status: Session.Status.draft.rawValue,
                updatedAt: Date(timeIntervalSinceReferenceDate: 11_000)
            ),
            pinnedDiagnostics: parentMismatchDiagnostics
        )

        XCTAssertNil(childMismatchPlan.rowToUpdate)
        XCTAssertEqual(childMismatchPlan.remoteNewerSkippedCount, 1)
        XCTAssertNil(parentMismatchPlan.rowToUpdate)
        XCTAssertEqual(parentMismatchPlan.remoteNewerSkippedCount, 1)
    }

    @MainActor
    func testSelectedSessionLifecycleReplayPayloadExcludesSealAndAuditFields() throws {
        let plan = AppState.makeNormalizedSessionLifecycleReplayPlan(
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            metadata: metadata(),
            localSession: completedLocalSession(),
            remoteSession: remoteLifecycleSession(
                status: "draft",
                updatedAt: Date(timeIntervalSinceReferenceDate: 10_100)
            )
        )
        guard let row = plan.rowToUpdate else {
            XCTFail("Expected lifecycle replay row to be planned")
            return
        }

        let keys = try AppState.normalizedSessionLifecycleReplayPayloadKeysTestOnly(row: row)

        XCTAssertTrue(keys.contains("status"))
        XCTAssertTrue(keys.contains("completed_at"))
        XCTAssertFalse(keys.contains("is_sealed"))
        XCTAssertFalse(keys.contains("updated_by"))
        XCTAssertFalse(keys.contains("re_export_expires_at"))
        XCTAssertFalse(keys.contains("title"))
        XCTAssertFalse(keys.contains("capture_profile"))
    }

    @MainActor
    func testSelectedSessionLifecycleReplayPostReplayDiagnosticsStayPinnedAfterSelectionChanges() async throws {
        let fixture = try makeAppFixture(
            environment: selectedSessionReplayEnvironment,
            canonicalReadRemoteSnapshotFetchOverride: { _, propertyID, sessionID in
                self.canonicalRemoteSnapshot(
                    propertyID: propertyID ?? self.propertyID,
                    sessionID: sessionID ?? self.sessionID,
                    status: "draft",
                    shotCount: 1,
                    observationCount: 1
                )
            }
        )
        defer { tearDownAppFixture(fixture) }
        configureSelectedSessionReplayFixture(fixture)
        var diagnosticsOrgID: UUID?
        var diagnosticsPropertyID: UUID?
        var diagnosticsSessionID: UUID?

        let result = await fixture.appState.replaySelectedSessionLifecycleShadowWriteForSelectedSession(
            productionValidationEvidence: passingPackageValidationReport(),
            replayOperation: { _, _, _ in
                await MainActor.run {
                    _ = self.selectDifferentSessionDuringReplay(fixture)
                }
                return AppState.NormalizedBackfillEntityResult(
                    kind: .session,
                    attemptedCount: 1,
                    upsertedCount: 1,
                    skippedCount: 0,
                    failedCount: 0,
                    message: "session_lifecycle_replayed"
                )
            },
            diagnosticsAfterReplayOperation: { orgID, propertyID, sessionID in
                diagnosticsOrgID = orgID
                diagnosticsPropertyID = propertyID
                diagnosticsSessionID = sessionID
                return self.canonicalDiagnostics(
                    remoteObservationCount: 1,
                    result: .remoteMatchesLocal,
                    recommendation: "remote_candidate_after_session_lifecycle_replay",
                    countParity: true,
                    statusParity: true
                )
            }
        )

        let diagnostics = fixture.appState._debugLocalDiagnosticsForTests().sessionSnapshotUpload
        XCTAssertTrue(result.allowed)
        XCTAssertEqual(diagnosticsOrgID, orgID)
        XCTAssertEqual(diagnosticsPropertyID, propertyID)
        XCTAssertEqual(diagnosticsSessionID, sessionID)
        XCTAssertEqual(result.diagnosticsAfterReplay?.propertyID, propertyID)
        XCTAssertEqual(result.diagnosticsAfterReplay?.sessionID, sessionID)
        XCTAssertEqual(diagnostics.lastCanonicalReadDiagnosticsPropertyID, propertyID)
        XCTAssertEqual(diagnostics.lastCanonicalReadDiagnosticsSessionID, sessionID)
    }

    @MainActor
    func testSelectedSessionLifecycleReplayRefreshesStatusParityAfterReplay() async throws {
        var remoteStatus = "draft"
        let fixture = try makeAppFixture(
            environment: selectedSessionReplayEnvironment,
            canonicalReadRemoteSnapshotFetchOverride: { _, propertyID, sessionID in
                self.canonicalRemoteSnapshot(
                    propertyID: propertyID ?? self.propertyID,
                    sessionID: sessionID ?? self.sessionID,
                    status: remoteStatus,
                    shotCount: 1,
                    observationCount: 1
                )
            }
        )
        defer { tearDownAppFixture(fixture) }
        configureSelectedSessionReplayFixture(fixture)
        var replayedOrgID: UUID?
        var replayedPropertyID: UUID?
        var replayedSessionID: UUID?

        let result = await fixture.appState.replaySelectedSessionLifecycleShadowWriteForSelectedSession(
            productionValidationEvidence: passingPackageValidationReport(),
            replayOperation: { orgID, propertyID, sessionID in
                replayedOrgID = orgID
                replayedPropertyID = propertyID
                replayedSessionID = sessionID
                remoteStatus = "completed"
                return AppState.NormalizedBackfillEntityResult(
                    kind: .session,
                    attemptedCount: 1,
                    upsertedCount: 1,
                    skippedCount: 0,
                    failedCount: 0,
                    message: "session_lifecycle_replayed"
                )
            }
        )

        let diagnostics = fixture.appState._debugLocalDiagnosticsForTests().sessionSnapshotUpload
        XCTAssertTrue(result.allowed)
        XCTAssertEqual(replayedOrgID, orgID)
        XCTAssertEqual(replayedPropertyID, propertyID)
        XCTAssertEqual(replayedSessionID, sessionID)
        XCTAssertEqual(result.replayResult?.upsertedCount, 1)
        XCTAssertEqual(result.diagnosticsAfterReplay?.statusParity, true)
        XCTAssertEqual(diagnostics.lastCanonicalReadDiagnosticsStatusParity, true)
        XCTAssertEqual(diagnostics.lastNormalizedBackfillPlannedSessionUpserts, 1)
        XCTAssertEqual(diagnostics.lastNormalizedBackfillExecutedEntityCount, 1)
    }

    @MainActor
    func testSelectedSessionLifecycleReplayNormalizesPostReplayRemoteNewerWhenSemanticParityIsClean() async throws {
        let fixture = try makeAppFixture(
            environment: selectedSessionReplayProductionValidationEnvironment,
            canonicalReadRemoteSnapshotFetchOverride: { _, propertyID, sessionID in
                self.canonicalRemoteSnapshot(
                    propertyID: propertyID ?? self.propertyID,
                    sessionID: sessionID ?? self.sessionID,
                    status: "completed",
                    shotCount: 1,
                    observationCount: 1
                )
            }
        )
        defer { tearDownAppFixture(fixture) }
        configureSelectedSessionReplayFixture(fixture)

        let result = await fixture.appState.replaySelectedSessionLifecycleShadowWriteForSelectedSession(
            productionValidationEvidence: passingPackageValidationReport(),
            replayOperation: { _, _, _ in
                AppState.NormalizedBackfillEntityResult(
                    kind: .session,
                    attemptedCount: 1,
                    upsertedCount: 1,
                    skippedCount: 0,
                    failedCount: 0,
                    message: "session_lifecycle_replayed"
                )
            },
            diagnosticsAfterReplayOperation: { _, _, _ in
                self.canonicalDiagnostics(
                    remoteObservationCount: 1,
                    result: .remoteNewerCandidate,
                    recommendation: "manual_review_remote_candidate",
                    countParity: true,
                    statusParity: true,
                    localUpdatedAt: Date(timeIntervalSinceReferenceDate: 10_600),
                    remoteUpdatedAt: Date(timeIntervalSinceReferenceDate: 12_000)
                )
            }
        )

        let diagnostics = fixture.appState._debugLocalDiagnosticsForTests().sessionSnapshotUpload
        XCTAssertTrue(result.allowed)
        XCTAssertEqual(result.diagnosticsAfterReplay?.result, .remoteMatchesLocal)
        XCTAssertEqual(result.diagnosticsAfterReplay?.canonicalRecommendation, "remote_candidate_after_replay_validation")
        XCTAssertEqual(diagnostics.lastCanonicalReadDiagnosticsResult, AppState.CanonicalReadDiagnosticResult.remoteMatchesLocal.rawValue)
        XCTAssertEqual(diagnostics.lastCanonicalReadDiagnosticsRecommendation, "remote_candidate_after_replay_validation")
        XCTAssertEqual(diagnostics.lastNormalizedBackfillRemoteNewerConflictCount, 0)
        XCTAssertTrue(diagnostics.lastCanonicalReadCandidateAllowed)
        XCTAssertEqual(diagnostics.lastCanonicalReadCandidateBlockedReason, "none")
    }

    @MainActor
    func testSelectedSessionDiagnosticsRunnerReturnsNormalizedDiagnosticsAfterLifecycleReplay() async throws {
        let remoteUpdatedAt = Date().addingTimeInterval(120)
        let fixture = try makeAppFixture(
            environment: selectedSessionReplayProductionValidationEnvironment,
            canonicalReadRemoteSnapshotFetchOverride: { _, propertyID, sessionID in
                self.canonicalRemoteSnapshot(
                    propertyID: propertyID ?? self.propertyID,
                    sessionID: sessionID ?? self.sessionID,
                    status: "completed",
                    shotCount: 1,
                    observationCount: 1,
                    updatedAt: remoteUpdatedAt
                )
            }
        )
        defer { tearDownAppFixture(fixture) }
        configureSelectedSessionReplayFixture(fixture)
        try fixture.appState.sharedLocalStore.saveSessionMetadataAtomically(
            propertyID: propertyID,
            sessionID: sessionID,
            metadata: metadata()
        )

        let replay = await fixture.appState.replaySelectedSessionLifecycleShadowWriteForSelectedSession(
            productionValidationEvidence: passingPackageValidationReport(),
            replayOperation: { _, _, _ in
                AppState.NormalizedBackfillEntityResult(
                    kind: .session,
                    attemptedCount: 1,
                    upsertedCount: 1,
                    skippedCount: 0,
                    failedCount: 0,
                    message: "session_lifecycle_replayed"
                )
            }
        )
        let diagnosticsResult = await fixture.appState.runCanonicalReadDiagnosticsForSelectedSession(
            productionValidationEvidence: passingPackageValidationReport()
        )

        XCTAssertTrue(replay.allowed)
        XCTAssertEqual(replay.diagnosticsAfterReplay?.result, .remoteMatchesLocal)
        XCTAssertEqual(diagnosticsResult.result, .remoteMatchesLocal)
        XCTAssertEqual(diagnosticsResult.canonicalRecommendation, "remote_candidate_after_replay_validation")
        XCTAssertNil(diagnosticsResult.blockedReason)
        let diagnostics = fixture.appState._debugLocalDiagnosticsForTests().sessionSnapshotUpload
        XCTAssertEqual(diagnostics.lastCanonicalReadDiagnosticsResult, AppState.CanonicalReadDiagnosticResult.remoteMatchesLocal.rawValue)
        XCTAssertEqual(diagnostics.lastNormalizedBackfillRemoteNewerConflictCount, 0)
        XCTAssertTrue(diagnostics.lastCanonicalReadCandidateAllowed)
    }

    @MainActor
    func testCanonicalCandidateOverlayConsumesNormalizedDiagnosticsAfterLifecycleReplay() async throws {
        let remoteUpdatedAt = Date().addingTimeInterval(120)
        let fixture = try makeAppFixture(
            environment: selectedSessionReplayProductionValidationEnvironment,
            canonicalReadRemoteSnapshotFetchOverride: { _, propertyID, sessionID in
                self.canonicalRemoteSnapshot(
                    propertyID: propertyID ?? self.propertyID,
                    sessionID: sessionID ?? self.sessionID,
                    status: "completed",
                    shotCount: 1,
                    observationCount: 1,
                    updatedAt: remoteUpdatedAt
                )
            }
        )
        defer { tearDownAppFixture(fixture) }
        configureSelectedSessionReplayFixture(fixture)
        try fixture.appState.sharedLocalStore.saveSessionMetadataAtomically(
            propertyID: propertyID,
            sessionID: sessionID,
            metadata: metadata()
        )

        let replay = await fixture.appState.replaySelectedSessionLifecycleShadowWriteForSelectedSession(
            productionValidationEvidence: passingPackageValidationReport(),
            replayOperation: { _, _, _ in
                AppState.NormalizedBackfillEntityResult(
                    kind: .session,
                    attemptedCount: 1,
                    upsertedCount: 1,
                    skippedCount: 0,
                    failedCount: 0,
                    message: "session_lifecycle_replayed"
                )
            }
        )
        let overlay = await fixture.appState.buildCanonicalCandidateOverlayForSelectedSession(
            productionValidationEvidence: passingPackageValidationReport()
        )

        let diagnostics = fixture.appState._debugLocalDiagnosticsForTests().sessionSnapshotUpload
        let reportText = AppState.canonicalReadRolloutReportText(diagnostics)
        XCTAssertTrue(replay.allowed)
        XCTAssertTrue(overlay.allowed)
        XCTAssertEqual(diagnostics.lastCanonicalReadDiagnosticsResult, AppState.CanonicalReadDiagnosticResult.remoteMatchesLocal.rawValue)
        XCTAssertEqual(diagnostics.lastNormalizedBackfillRemoteNewerConflictCount, 0)
        XCTAssertTrue(diagnostics.lastCanonicalReadCandidateAllowed)
        XCTAssertEqual(diagnostics.lastCanonicalReadCandidateBlockedReason, "none")
        XCTAssertTrue(diagnostics.lastCanonicalCandidateOverlayAllowed)
        XCTAssertEqual(diagnostics.lastCanonicalCandidateOverlayComparisonResult, AppState.CanonicalCandidateOverlayComparisonResult.candidateMatchesLocal.rawValue)
        XCTAssertTrue(reportText.contains("- canonical_read_result: remote_matches_local"))
        XCTAssertTrue(reportText.contains("- remote_newer_conflicts: 0"))
        XCTAssertTrue(reportText.contains("- candidate_allowed: true"))
        XCTAssertTrue(reportText.contains("- overlay_comparison_result: candidate_matches_local"))
    }

    @MainActor
    func testIdempotentCurrentLifecycleReplayAfterPriorExactScopeReplayPreservesNormalizationMarker() async throws {
        let remoteUpdatedAt = Date().addingTimeInterval(120)
        let fixture = try makeAppFixture(
            environment: selectedSessionReplayProductionValidationEnvironment,
            canonicalReadRemoteSnapshotFetchOverride: { _, propertyID, sessionID in
                self.canonicalRemoteSnapshot(
                    propertyID: propertyID ?? self.propertyID,
                    sessionID: sessionID ?? self.sessionID,
                    status: "completed",
                    shotCount: 1,
                    observationCount: 1,
                    updatedAt: remoteUpdatedAt
                )
            }
        )
        defer { tearDownAppFixture(fixture) }
        configureSelectedSessionReplayFixture(fixture)
        try fixture.appState.sharedLocalStore.saveSessionMetadataAtomically(
            propertyID: propertyID,
            sessionID: sessionID,
            metadata: metadata()
        )

        let firstReplay = await fixture.appState.replaySelectedSessionLifecycleShadowWriteForSelectedSession(
            productionValidationEvidence: passingPackageValidationReport(),
            replayOperation: { _, _, _ in
                AppState.NormalizedBackfillEntityResult(
                    kind: .session,
                    attemptedCount: 1,
                    upsertedCount: 1,
                    skippedCount: 0,
                    failedCount: 0,
                    message: "session_lifecycle_replayed"
                )
            }
        )
        let secondReplay = await fixture.appState.replaySelectedSessionLifecycleShadowWriteForSelectedSession(
            productionValidationEvidence: passingPackageValidationReport(),
            replayOperation: { _, _, _ in
                AppState.NormalizedBackfillEntityResult(
                    kind: .session,
                    attemptedCount: 1,
                    upsertedCount: 0,
                    skippedCount: 1,
                    failedCount: 0,
                    message: "session_lifecycle_already_current"
                )
            }
        )
        let diagnosticsResult = await fixture.appState.runCanonicalReadDiagnosticsForSelectedSession(
            productionValidationEvidence: passingPackageValidationReport()
        )

        let diagnostics = fixture.appState._debugLocalDiagnosticsForTests().sessionSnapshotUpload
        XCTAssertTrue(firstReplay.allowed)
        XCTAssertTrue(secondReplay.allowed)
        XCTAssertEqual(secondReplay.replayResult?.upsertedCount, 0)
        XCTAssertEqual(secondReplay.replayResult?.skippedCount, 1)
        XCTAssertTrue(diagnostics.lastSelectedSessionLifecycleReplaySucceeded)
        XCTAssertEqual(diagnostics.lastSelectedSessionLifecycleReplayOrgID, orgID)
        XCTAssertEqual(diagnostics.lastSelectedSessionLifecycleReplayPropertyID, propertyID)
        XCTAssertEqual(diagnostics.lastSelectedSessionLifecycleReplaySessionID, sessionID)
        XCTAssertGreaterThan(diagnostics.lastSelectedSessionLifecycleReplayExecutedEntityCount, 0)
        XCTAssertEqual(secondReplay.diagnosticsAfterReplay?.result, .remoteMatchesLocal)
        XCTAssertEqual(diagnosticsResult.result, .remoteMatchesLocal)
        XCTAssertEqual(diagnostics.lastNormalizedBackfillRemoteNewerConflictCount, 0)
    }

    @MainActor
    func testIdempotentCurrentLifecycleReplayWithCleanExactScopeDiagnosticsEstablishesNormalizationMarker() async throws {
        let remoteUpdatedAt = Date().addingTimeInterval(120)
        let fixture = try makeAppFixture(
            environment: selectedSessionReplayProductionValidationEnvironment,
            canonicalReadRemoteSnapshotFetchOverride: { _, propertyID, sessionID in
                self.canonicalRemoteSnapshot(
                    propertyID: propertyID ?? self.propertyID,
                    sessionID: sessionID ?? self.sessionID,
                    status: "completed",
                    shotCount: 1,
                    observationCount: 1,
                    updatedAt: remoteUpdatedAt
                )
            }
        )
        defer { tearDownAppFixture(fixture) }
        configureSelectedSessionReplayFixture(fixture)
        try fixture.appState.sharedLocalStore.saveSessionMetadataAtomically(
            propertyID: propertyID,
            sessionID: sessionID,
            metadata: metadata()
        )

        let replay = await fixture.appState.replaySelectedSessionLifecycleShadowWriteForSelectedSession(
            productionValidationEvidence: passingPackageValidationReport(),
            replayOperation: { _, _, _ in
                AppState.NormalizedBackfillEntityResult(
                    kind: .session,
                    attemptedCount: 1,
                    upsertedCount: 0,
                    skippedCount: 1,
                    failedCount: 0,
                    message: "session_lifecycle_already_current"
                )
            }
        )

        let diagnostics = fixture.appState._debugLocalDiagnosticsForTests().sessionSnapshotUpload
        XCTAssertTrue(replay.allowed)
        XCTAssertEqual(replay.replayResult?.upsertedCount, 0)
        XCTAssertEqual(replay.replayResult?.skippedCount, 1)
        XCTAssertEqual(replay.diagnosticsAfterReplay?.result, .remoteMatchesLocal)
        XCTAssertTrue(diagnostics.lastSelectedSessionLifecycleReplaySucceeded)
        XCTAssertEqual(diagnostics.lastSelectedSessionLifecycleReplayOrgID, orgID)
        XCTAssertEqual(diagnostics.lastSelectedSessionLifecycleReplayPropertyID, propertyID)
        XCTAssertEqual(diagnostics.lastSelectedSessionLifecycleReplaySessionID, sessionID)
        XCTAssertGreaterThan(diagnostics.lastSelectedSessionLifecycleReplayExecutedEntityCount, 0)
        XCTAssertEqual(diagnostics.lastCanonicalReadDiagnosticsResult, AppState.CanonicalReadDiagnosticResult.remoteMatchesLocal.rawValue)
        XCTAssertEqual(diagnostics.lastNormalizedBackfillRemoteNewerConflictCount, 0)
        XCTAssertTrue(diagnostics.lastCanonicalReadCandidateAllowed)
    }

    @MainActor
    func testSelectedSessionLifecycleReplayDoesNotActivateSwitchReadsOrEnableBroadReads() async throws {
        let fixture = try makeAppFixture(
            environment: selectedSessionReplayEnvironment,
            canonicalReadRemoteSnapshotFetchOverride: { _, propertyID, sessionID in
                self.canonicalRemoteSnapshot(
                    propertyID: propertyID ?? self.propertyID,
                    sessionID: sessionID ?? self.sessionID,
                    status: "draft",
                    shotCount: 1,
                    observationCount: 1
                )
            }
        )
        defer { tearDownAppFixture(fixture) }
        configureSelectedSessionReplayFixture(fixture)

        let result = await fixture.appState.replaySelectedSessionLifecycleShadowWriteForSelectedSession(
            productionValidationEvidence: passingPackageValidationReport(),
            replayOperation: { _, _, _ in
                AppState.NormalizedBackfillEntityResult(
                    kind: .session,
                    attemptedCount: 1,
                    upsertedCount: 1,
                    skippedCount: 0,
                    failedCount: 0,
                    message: "session_lifecycle_replayed"
                )
            }
        )

        let diagnostics = fixture.appState._debugLocalDiagnosticsForTests().sessionSnapshotUpload
        XCTAssertTrue(result.allowed)
        XCTAssertFalse(fixture.appState.backendFeatureFlags.supabaseReadEnabled)
        XCTAssertFalse(diagnostics.lastCanonicalReadCandidateProductionWideEnabled)
        XCTAssertEqual(diagnostics.lastCanonicalCandidateActivationActiveSource, "local")
        XCTAssertNotEqual(diagnostics.lastCanonicalCandidateActivationActiveSource, "canonical_candidate")
        XCTAssertTrue(diagnostics.lastCanonicalReadsRemainBlocked)
        XCTAssertTrue(diagnostics.lastNormalizedBackfillProductionBlocked)
        XCTAssertTrue(diagnostics.lastCanonicalCandidateActivationProductionBlocked)
    }

    func testFlaggedLocalObservationReplaysExactlyOneRemoteObservation() async {
        let plan = replayPlan()
        var remoteRows: [AppState.NormalizedObservationReplayRow] = []

        let result = await AppState.executeNormalizedObservationReplayTestOnly(
            plan: plan,
            targetClassification: .approvedProductionValidation
        ) { rows in
            remoteRows.append(contentsOf: rows)
            return rows.count
        }

        XCTAssertTrue(plan.allowed)
        XCTAssertEqual(plan.rowsToUpsert.count, 1)
        XCTAssertEqual(result.upsertedCount, 1)
        XCTAssertEqual(remoteRows.count, 1)
        XCTAssertEqual(remoteRows[0].id, issueID)
        XCTAssertEqual(remoteRows[0].orgID, orgID)
        XCTAssertEqual(remoteRows[0].propertyID, propertyID)
        XCTAssertEqual(remoteRows[0].sessionID, sessionID)
        XCTAssertEqual(remoteRows[0].shotID, shotID)
        XCTAssertEqual(remoteRows[0].category, "flagged_issue")
        XCTAssertEqual(remoteRows[0].status, "active")
    }

    func testInsertOnlyReplayHappyPathInsertsExactlyOneRow() async {
        let plan = replayPlan()

        let replay = await executeInsertOnlyReplay(plan: plan, startingRows: [])

        XCTAssertEqual(replay.result.upsertedCount, 1)
        XCTAssertEqual(replay.result.skippedCount, 0)
        XCTAssertEqual(replay.result.failedCount, 0)
        XCTAssertEqual(replay.result.message, "observation_rows_inserted")
        XCTAssertEqual(replay.remoteRows.count, 1)
        XCTAssertEqual(replay.remoteRows[0].id, issueID)
        XCTAssertEqual(replay.remoteRows[0].orgID, orgID)
        XCTAssertEqual(replay.remoteRows[0].propertyID, propertyID)
        XCTAssertEqual(replay.remoteRows[0].sessionID, sessionID)
    }

    @MainActor
    func testMissingIssueWriterDoesNotReportInsertedObservation() async throws {
        let fixture = try makeAppFixture()
        defer { tearDownAppFixture(fixture) }
        let plan = replayPlan()

        let result = await AppState.executeNormalizedObservationReplayInsertOnlyTestOnly(
            plan: plan,
            targetClassification: .localDev
        ) { rows in
            try await fixture.appState._debugInsertObservationRowsFailClosedForTests(rows)
        }

        XCTAssertEqual(result.upsertedCount, 0)
        XCTAssertEqual(result.skippedCount, 0)
        XCTAssertEqual(result.failedCount, 1)
        XCTAssertTrue(result.message.contains("Missing issue writer"))
    }

    @MainActor
    func testInviteUserToOrganizationMissingClientDoesNotThrowObservationReplayError() async throws {
        let fixture = try makeAppFixture()
        defer { tearDownAppFixture(fixture) }

        do {
            try await fixture.appState.inviteUserToOrganization(
                email: "review@example.com",
                role: "member",
                orgID: orgID
            )
        } catch {
            let nsError = error as NSError
            XCTAssertNotEqual(nsError.domain, "ScoutCapture.ObservationReplay")
            throw error
        }
    }

    func testInsertOnlyDuplicateExactSessionResolvesIdempotentAfterConfirmation() async {
        let plan = replayPlan()
        let existing = AppState.CanonicalReadRemoteObservationRow(
            id: issueID,
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            updatedAt: Date(timeIntervalSinceReferenceDate: 10_250),
            deletedAt: nil
        )

        let replay = await executeInsertOnlyReplay(plan: plan, startingRows: [existing])

        XCTAssertEqual(replay.result.upsertedCount, 0)
        XCTAssertEqual(replay.result.skippedCount, 1)
        XCTAssertEqual(replay.result.failedCount, 0)
        XCTAssertEqual(replay.result.message, "observation_duplicate_exact_scope_idempotent")
        XCTAssertEqual(replay.remoteRows, [existing])
    }

    func testInsertOnlyDuplicateWrongSessionDoesNotMoveOrUpdateExistingRow() async {
        let plan = replayPlan()
        let existingWrongSession = AppState.CanonicalReadRemoteObservationRow(
            id: issueID,
            orgID: orgID,
            propertyID: propertyID,
            sessionID: UUID(uuidString: "77777777-7777-7777-7777-777777777777")!,
            updatedAt: Date(timeIntervalSinceReferenceDate: 10_250),
            deletedAt: nil
        )

        let replay = await executeInsertOnlyReplay(plan: plan, startingRows: [existingWrongSession])

        XCTAssertEqual(replay.result.upsertedCount, 0)
        XCTAssertEqual(replay.result.skippedCount, 0)
        XCTAssertEqual(replay.result.failedCount, 1)
        XCTAssertEqual(replay.result.message, "remote_observation_parent_mismatch")
        XCTAssertEqual(replay.remoteRows, [existingWrongSession])
    }

    func testInsertOnlyDuplicateWrongPropertyBlocksBeforeMutation() async {
        let plan = replayPlan()
        let existingWrongProperty = AppState.CanonicalReadRemoteObservationRow(
            id: issueID,
            orgID: orgID,
            propertyID: UUID(uuidString: "88888888-8888-8888-8888-888888888888")!,
            sessionID: sessionID,
            updatedAt: Date(timeIntervalSinceReferenceDate: 10_250),
            deletedAt: nil
        )

        let replay = await executeInsertOnlyReplay(plan: plan, startingRows: [existingWrongProperty])

        XCTAssertEqual(replay.result.upsertedCount, 0)
        XCTAssertEqual(replay.result.skippedCount, 0)
        XCTAssertEqual(replay.result.failedCount, 1)
        XCTAssertEqual(replay.result.message, "remote_observation_parent_mismatch")
        XCTAssertEqual(replay.remoteRows, [existingWrongProperty])
    }

    func testReplayIsIdempotentWhenRemoteObservationExists() async {
        let existing = AppState.CanonicalReadRemoteObservationRow(
            id: issueID,
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            updatedAt: Date(timeIntervalSinceReferenceDate: 10_250),
            deletedAt: nil
        )
        let plan = replayPlan(remoteObservations: [existing])
        var operationCalled = false

        let result = await AppState.executeNormalizedObservationReplayTestOnly(
            plan: plan,
            targetClassification: .approvedStaging
        ) { rows in
            operationCalled = true
            return rows.count
        }

        XCTAssertTrue(plan.allowed)
        XCTAssertTrue(plan.rowsToUpsert.isEmpty)
        XCTAssertEqual(plan.existingSkippedCount, 1)
        XCTAssertFalse(operationCalled)
        XCTAssertEqual(result.upsertedCount, 0)
        XCTAssertEqual(result.skippedCount, 1)
    }

    func testWrongOrgPropertyOrSessionBlocksObservationReplay() {
        let wrongOrgPlan = AppState.makeNormalizedObservationReplayPlan(
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            metadata: metadata(orgID: UUID(uuidString: "99999999-9999-9999-9999-999999999999")!),
            remoteProperties: remoteProperties(),
            remoteSessions: remoteSessions(),
            remoteObservations: []
        )
        let wrongPropertyParentPlan = AppState.makeNormalizedObservationReplayPlan(
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            metadata: metadata(),
            remoteProperties: remoteProperties(),
            remoteSessions: remoteSessions(propertyID: UUID(uuidString: "88888888-8888-8888-8888-888888888888")!),
            remoteObservations: []
        )
        let wrongRemoteObservationParentPlan = replayPlan(
            remoteObservations: [
                AppState.CanonicalReadRemoteObservationRow(
                    id: issueID,
                    orgID: orgID,
                    sessionID: UUID(uuidString: "77777777-7777-7777-7777-777777777777")!,
                    updatedAt: Date(timeIntervalSinceReferenceDate: 10_250),
                    deletedAt: nil
                )
            ]
        )

        XCTAssertFalse(wrongOrgPlan.allowed)
        XCTAssertEqual(wrongOrgPlan.blockedReason, "local_snapshot_parent_scope_mismatch")
        XCTAssertFalse(wrongPropertyParentPlan.allowed)
        XCTAssertEqual(wrongPropertyParentPlan.blockedReason, "remote_session_parent_not_verified")
        XCTAssertFalse(wrongRemoteObservationParentPlan.allowed)
        XCTAssertEqual(wrongRemoteObservationParentPlan.blockedReason, "remote_observation_parent_mismatch")
    }

    func testSameObservationIDWrongSessionDiscoveredByIDPreflightBlocksBeforeUpsert() async {
        let scopedPlan = replayPlan(remoteObservations: [])
        let wrongSessionPreflightRows = AppState.mergedObservationReplayPreflightRows(
            scopedSessionRows: [],
            idPreflightRows: [
                AppState.CanonicalReadRemoteObservationRow(
                    id: issueID,
                    orgID: orgID,
                    propertyID: propertyID,
                    sessionID: UUID(uuidString: "77777777-7777-7777-7777-777777777777")!,
                    updatedAt: Date(timeIntervalSinceReferenceDate: 10_250),
                    deletedAt: nil
                )
            ]
        )
        let preflightPlan = AppState.makeNormalizedObservationReplayPlan(
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            metadata: metadata(),
            remoteProperties: remoteProperties(),
            remoteSessions: remoteSessions(),
            remoteObservations: wrongSessionPreflightRows
        )
        var operationCalled = false

        let result = await AppState.executeNormalizedObservationReplayTestOnly(
            plan: preflightPlan,
            targetClassification: .approvedStaging
        ) { rows in
            operationCalled = true
            return rows.count
        }

        XCTAssertTrue(scopedPlan.allowed)
        XCTAssertEqual(scopedPlan.rowsToUpsert.count, 1)
        XCTAssertFalse(preflightPlan.allowed)
        XCTAssertEqual(preflightPlan.blockedReason, "remote_observation_parent_mismatch")
        XCTAssertFalse(operationCalled)
        XCTAssertEqual(result.upsertedCount, 0)
        XCTAssertEqual(result.failedCount, 1)
    }

    func testSameObservationIDWrongPropertyBlocksBeforeUpsert() async {
        let wrongPropertyPreflightRows = AppState.mergedObservationReplayPreflightRows(
            scopedSessionRows: [],
            idPreflightRows: [
                AppState.CanonicalReadRemoteObservationRow(
                    id: issueID,
                    orgID: orgID,
                    propertyID: UUID(uuidString: "88888888-8888-8888-8888-888888888888")!,
                    sessionID: sessionID,
                    updatedAt: Date(timeIntervalSinceReferenceDate: 10_250),
                    deletedAt: nil
                )
            ]
        )
        let preflightPlan = AppState.makeNormalizedObservationReplayPlan(
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            metadata: metadata(),
            remoteProperties: remoteProperties(),
            remoteSessions: remoteSessions(),
            remoteObservations: wrongPropertyPreflightRows
        )
        var operationCalled = false

        let result = await AppState.executeNormalizedObservationReplayTestOnly(
            plan: preflightPlan,
            targetClassification: .approvedStaging
        ) { rows in
            operationCalled = true
            return rows.count
        }

        XCTAssertFalse(preflightPlan.allowed)
        XCTAssertEqual(preflightPlan.blockedReason, "remote_observation_parent_mismatch")
        XCTAssertFalse(operationCalled)
        XCTAssertEqual(result.upsertedCount, 0)
        XCTAssertEqual(result.failedCount, 1)
    }

    func testSoftDeletedExactSessionObservationIsSkippedNotUndeleted() async {
        let softDeletedRemote = AppState.CanonicalReadRemoteObservationRow(
            id: issueID,
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            updatedAt: Date(timeIntervalSinceReferenceDate: 10_250),
            deletedAt: Date(timeIntervalSinceReferenceDate: 10_300)
        )
        let plan = replayPlan(remoteObservations: [softDeletedRemote])
        var operationCalled = false

        let result = await AppState.executeNormalizedObservationReplayTestOnly(
            plan: plan,
            targetClassification: .approvedStaging
        ) { rows in
            operationCalled = true
            return rows.count
        }

        XCTAssertTrue(plan.allowed)
        XCTAssertTrue(plan.rowsToUpsert.isEmpty)
        XCTAssertEqual(plan.softDeletedSkippedCount, 1)
        XCTAssertFalse(operationCalled)
        XCTAssertEqual(result.upsertedCount, 0)
        XCTAssertEqual(result.skippedCount, 1)
        XCTAssertEqual(result.message, "soft_deleted_remote_observations_preserved")
    }

    func testResolvedLocalIssueReplaysAsResolved() async {
        let plan = replayPlan(metadata: metadata(issueStatus: "resolved"))
        var operationCalled = false

        let result = await AppState.executeNormalizedObservationReplayTestOnly(
            plan: plan,
            targetClassification: .approvedStaging
        ) { rows in
            operationCalled = true
            XCTAssertEqual(rows.map(\.status), ["resolved"])
            return rows.count
        }

        XCTAssertTrue(plan.allowed)
        XCTAssertEqual(plan.attemptedCount, 1)
        XCTAssertEqual(plan.rowsToUpsert.first?.status, "resolved")
        XCTAssertTrue(operationCalled)
        XCTAssertEqual(result.upsertedCount, 1)
    }

    func testNewerRemoteObservationIsPreservedAndSkipped() async {
        let newerRemote = AppState.CanonicalReadRemoteObservationRow(
            id: issueID,
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            updatedAt: Date(timeIntervalSinceReferenceDate: 11_000),
            deletedAt: nil
        )
        let plan = replayPlan(remoteObservations: [newerRemote])
        var operationCalled = false

        let result = await AppState.executeNormalizedObservationReplayTestOnly(
            plan: plan,
            targetClassification: .approvedStaging
        ) { rows in
            operationCalled = true
            return rows.count
        }

        XCTAssertTrue(plan.allowed)
        XCTAssertTrue(plan.rowsToUpsert.isEmpty)
        XCTAssertEqual(plan.newerRemoteSkippedCount, 1)
        XCTAssertFalse(operationCalled)
        XCTAssertEqual(result.message, "newer_remote_observations_preserved")
        XCTAssertEqual(result.remoteNewerConflictCount, 1)
    }

    func testCanonicalDiagnosticsAfterReplayCountsLocalAndRemoteObservationsEqually() {
        let local = AppState.CanonicalReadLocalSnapshot(
            propertyID: propertyID,
            orgID: orgID,
            sessionID: sessionID,
            sessionPropertyID: propertyID,
            sessionStatus: "completed",
            shotCount: 10,
            issueObservationCount: 1,
            guidedCount: 0,
            updatedAt: Date(timeIntervalSinceReferenceDate: 10_600),
            localKnownStateSource: "verified_snapshot_payload",
            localPropertyFound: true,
            localSessionFound: true
        )
        let remote = AppState.CanonicalReadRemoteSnapshot(
            properties: remoteProperties(),
            sessions: remoteSessions(),
            shots: (0..<10).map { _ in
                AppState.CanonicalReadRemoteShotRow(id: UUID(), sessionID: sessionID, deletedAt: nil)
            },
            observations: [
                AppState.CanonicalReadRemoteObservationRow(
                    id: issueID,
                    orgID: orgID,
                    sessionID: sessionID,
                    updatedAt: Date(timeIntervalSinceReferenceDate: 10_250),
                    deletedAt: nil
                )
            ]
        )

        let result = AppState.makeCanonicalReadDiagnostics(
            checkedAt: Date(timeIntervalSinceReferenceDate: 10_700),
            activeOrganizationID: orgID,
            local: local,
            remote: remote
        )

        XCTAssertEqual(result.localIssueObservationCount, 1)
        XCTAssertEqual(result.remoteIssueObservationCount, 1)
        XCTAssertEqual(result.countParity, true)
        XCTAssertEqual(result.result, .remoteMatchesLocal)
    }

    func testCanonicalDiagnosticsCountsObservationUpdatesForSingleSessionIssue() {
        let local = canonicalLocalSnapshot()
        let remote = canonicalRemoteSnapshotWithObservationUpdates(
            observations: [canonicalRemoteObservation()],
            updates: [canonicalRemoteObservationUpdate()]
        )

        let result = AppState.makeCanonicalReadDiagnostics(
            checkedAt: Date(timeIntervalSinceReferenceDate: 10_700),
            activeOrganizationID: orgID,
            local: local,
            remote: remote
        )

        XCTAssertEqual(result.localIssueObservationCount, 1)
        XCTAssertEqual(result.remoteIssueObservationCount, 1)
        XCTAssertEqual(result.countParity, true)
        XCTAssertEqual(result.result, .remoteMatchesLocal)
        XCTAssertEqual(result.blockedReason, nil)
    }

    func testCanonicalDiagnosticsCountsCarriedForwardObservationUpdateForSelectedSession() {
        let session1ID = UUID(uuidString: "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa")!
        let local = canonicalLocalSnapshot()
        let remote = canonicalRemoteSnapshotWithObservationUpdates(
            observations: [canonicalRemoteObservation(sessionID: session1ID)],
            updates: [
                canonicalRemoteObservationUpdate(
                    updateType: "carried_forward"
                )
            ]
        )

        let result = AppState.makeCanonicalReadDiagnostics(
            checkedAt: Date(timeIntervalSinceReferenceDate: 10_700),
            activeOrganizationID: orgID,
            local: local,
            remote: remote
        )

        XCTAssertEqual(result.remoteIssueObservationCount, 1)
        XCTAssertEqual(result.countParity, true)
        XCTAssertEqual(result.result, .remoteMatchesLocal)
        XCTAssertEqual(result.parentOrgConsistent, true)
        XCTAssertEqual(result.parentPropertyConsistent, true)
    }

    func testCanonicalDiagnosticsCountsCarriedForwardAndNewSessionObservationUpdates() {
        let carriedIssueID = issueID
        let newIssueID = UUID(uuidString: "77777777-7777-7777-7777-777777777777")!
        let newShotID = UUID(uuidString: "88888888-8888-8888-8888-888888888888")!
        let local = canonicalLocalSnapshot(shotCount: 2, issueObservationCount: 2)
        let remote = canonicalRemoteSnapshotWithObservationUpdates(
            observations: [
                canonicalRemoteObservation(id: carriedIssueID, sessionID: UUID(uuidString: "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa")!),
                canonicalRemoteObservation(id: newIssueID)
            ],
            updates: [
                canonicalRemoteObservationUpdate(observationID: carriedIssueID, updateType: "carried_forward"),
                canonicalRemoteObservationUpdate(observationID: newIssueID, shotID: .some(newShotID), updateType: "created")
            ],
            shots: [
                AppState.CanonicalReadRemoteShotRow(id: shotID, sessionID: sessionID, deletedAt: nil),
                AppState.CanonicalReadRemoteShotRow(id: newShotID, sessionID: sessionID, deletedAt: nil)
            ]
        )

        let result = AppState.makeCanonicalReadDiagnostics(
            checkedAt: Date(timeIntervalSinceReferenceDate: 10_700),
            activeOrganizationID: orgID,
            local: local,
            remote: remote
        )

        XCTAssertEqual(result.localIssueObservationCount, 2)
        XCTAssertEqual(result.remoteIssueObservationCount, 2)
        XCTAssertEqual(result.countParity, true)
        XCTAssertEqual(result.result, .remoteMatchesLocal)
    }

    func testCanonicalDiagnosticsMissingObservationUpdateProducesPartialShadowWrite() {
        let local = canonicalLocalSnapshot()
        let remote = canonicalRemoteSnapshotWithObservationUpdates(
            observations: [canonicalRemoteObservation()],
            updates: []
        )

        let result = AppState.makeCanonicalReadDiagnostics(
            checkedAt: Date(timeIntervalSinceReferenceDate: 10_700),
            activeOrganizationID: orgID,
            local: local,
            remote: remote
        )
        let report = AppState.makeNormalizedParityGapReport(canonicalDiagnostics: result)

        XCTAssertEqual(result.remoteIssueObservationCount, 0)
        XCTAssertEqual(result.result, .divergentConflict)
        XCTAssertTrue(report.taxonomy.contains(.partialShadowWrite))
        XCTAssertFalse(report.taxonomy.contains(.missingRemoteChildren))
        XCTAssertEqual(report.missingChildCount, 1)
    }

    func testCanonicalDiagnosticsWrongObservationUpdateScopeBlocks() {
        let wrongSessionID = UUID(uuidString: "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa")!
        let local = canonicalLocalSnapshot()
        let remote = canonicalRemoteSnapshotWithObservationUpdates(
            observations: [canonicalRemoteObservation()],
            updates: [
                canonicalRemoteObservationUpdate(sessionID: wrongSessionID)
            ]
        )

        let result = AppState.makeCanonicalReadDiagnostics(
            checkedAt: Date(timeIntervalSinceReferenceDate: 10_700),
            activeOrganizationID: orgID,
            local: local,
            remote: remote
        )

        XCTAssertEqual(result.result, .parentMismatch)
        XCTAssertEqual(result.blockedReason, "remote_observation_update_session_mismatch")
        XCTAssertEqual(result.parentPropertyConsistent, false)
    }

    func testCanonicalDiagnosticsObservationUpdateParentMismatchBlocks() {
        let wrongPropertyID = UUID(uuidString: "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa")!
        let local = canonicalLocalSnapshot()
        let remote = canonicalRemoteSnapshotWithObservationUpdates(
            observations: [canonicalRemoteObservation(propertyID: wrongPropertyID)],
            updates: [canonicalRemoteObservationUpdate()]
        )

        let result = AppState.makeCanonicalReadDiagnostics(
            checkedAt: Date(timeIntervalSinceReferenceDate: 10_700),
            activeOrganizationID: orgID,
            local: local,
            remote: remote
        )

        XCTAssertEqual(result.result, .parentMismatch)
        XCTAssertEqual(result.blockedReason, "remote_observation_update_observation_property_mismatch")
        XCTAssertEqual(result.parentPropertyConsistent, false)
    }

    func testCanonicalDiagnosticsObservationUpdateShotParentMismatchBlocks() {
        let wrongSessionID = UUID(uuidString: "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa")!
        let local = canonicalLocalSnapshot()
        let remote = canonicalRemoteSnapshotWithObservationUpdates(
            observations: [canonicalRemoteObservation()],
            updates: [canonicalRemoteObservationUpdate()],
            shots: [AppState.CanonicalReadRemoteShotRow(id: shotID, sessionID: wrongSessionID, deletedAt: nil)]
        )

        let result = AppState.makeCanonicalReadDiagnostics(
            checkedAt: Date(timeIntervalSinceReferenceDate: 10_700),
            activeOrganizationID: orgID,
            local: local,
            remote: remote
        )

        XCTAssertEqual(result.result, .parentMismatch)
        XCTAssertEqual(result.blockedReason, "remote_observation_update_shot_parent_mismatch")
        XCTAssertEqual(result.parentPropertyConsistent, false)
    }

    func testCanonicalOverlayComparisonUsesObservationUpdateCounts() {
        let local = canonicalLocalSnapshot()
        let remote = canonicalRemoteSnapshotWithObservationUpdates(
            observations: [canonicalRemoteObservation()],
            updates: [canonicalRemoteObservationUpdate()]
        )
        let diagnostics = AppState.makeCanonicalReadDiagnostics(
            checkedAt: Date(timeIntervalSinceReferenceDate: 10_700),
            activeOrganizationID: orgID,
            local: local,
            remote: remote
        )
        let report = AppState.makeNormalizedParityGapReport(canonicalDiagnostics: diagnostics)
        let candidate = AppState.makeCanonicalReadCandidateDiagnostics(
            configuration: AppState.CanonicalReadCandidateConfiguration(
                enabled: true,
                orgAllowlist: [orgID],
                propertyAllowlist: [propertyID],
                sessionAllowlist: [sessionID],
                parityCompletenessThreshold: 0.95,
                mediaRecoveryConfidenceThreshold: 0.95
            ),
            targetClassification: .approvedStaging,
            canonicalDiagnostics: diagnostics,
            parityReport: report
        )
        let overlay = AppState.buildCanonicalCandidateOverlayTestOnly(
            targetClassification: .approvedStaging,
            canonicalDiagnostics: diagnostics,
            parityReport: report,
            candidateDiagnostics: candidate
        )
        let comparison = AppState.makeCanonicalCandidateOverlayComparison(
            canonicalDiagnostics: diagnostics,
            overlayResult: overlay,
            parityReport: report
        )

        XCTAssertTrue(candidate.allowed)
        XCTAssertTrue(overlay.allowed)
        XCTAssertEqual(overlay.overlay?.remoteIssueObservationCount, 1)
        XCTAssertEqual(comparison.remoteCandidateIssueObservationCount, 1)
        XCTAssertEqual(comparison.result, .candidateMatchesLocal)
    }

    func testCandidateCanProceedPastMissingRemoteChildrenAfterObservationReplay() async {
        let before = canonicalDiagnostics(
            remoteObservationCount: 0,
            result: .divergentConflict,
            recommendation: "local_first_block_canonical_read",
            countParity: false
        )
        let beforeReport = AppState.makeNormalizedParityGapReport(canonicalDiagnostics: before)
        let beforeCandidate = AppState.makeCanonicalReadCandidateDiagnostics(
            configuration: AppState.CanonicalReadCandidateConfiguration(
                enabled: true,
                orgAllowlist: [orgID],
                propertyAllowlist: [propertyID],
                sessionAllowlist: [sessionID],
                parityCompletenessThreshold: 0.95,
                mediaRecoveryConfidenceThreshold: 0.95
            ),
            targetClassification: .approvedStaging,
            canonicalDiagnostics: before,
            parityReport: beforeReport
        )
        let replay = await AppState.executeNormalizedObservationReplayTestOnly(
            plan: replayPlan(),
            targetClassification: .approvedStaging
        ) { rows in rows.count }
        let after = canonicalDiagnostics(
            remoteObservationCount: 1,
            result: .remoteMatchesLocal,
            recommendation: "remote_candidate_after_replay_validation",
            countParity: true
        )
        let afterReport = AppState.makeNormalizedParityGapReport(canonicalDiagnostics: after)
        let validation = AppState.validateNormalizedBackfillReplay(
            before: before,
            after: after,
            execution: AppState.NormalizedBackfillReplayExecutionResult(
                allowed: true,
                blockedReason: nil,
                productionBlocked: false,
                attemptedEntityCount: replay.attemptedCount,
                executedEntityCount: replay.upsertedCount,
                skippedEntityCount: replay.skippedCount,
                failedEntityCount: replay.failedCount,
                remoteNewerConflictCount: 0,
                results: [replay],
                noBehaviorChangedText: "No behavior changed: observation replay validation does not switch canonical reads."
            )
        )
        let candidate = AppState.makeCanonicalReadCandidateDiagnostics(
            configuration: AppState.CanonicalReadCandidateConfiguration(
                enabled: true,
                orgAllowlist: [orgID],
                propertyAllowlist: [propertyID],
                sessionAllowlist: [sessionID],
                parityCompletenessThreshold: 0.95,
                mediaRecoveryConfidenceThreshold: 0.95
            ),
            targetClassification: .approvedStaging,
            canonicalDiagnostics: after,
            parityReport: afterReport,
            replayValidation: validation
        )

        XCTAssertEqual(beforeReport.missingChildCount, 1)
        XCTAssertTrue(beforeCandidate.blockedReason?.contains("missing_remote_children") == true)
        XCTAssertEqual(afterReport.missingChildCount, 0)
        XCTAssertFalse(afterReport.taxonomy.contains(.missingRemoteChildren))
        XCTAssertTrue(validation.remainingCanonicalBlockers.isEmpty)
        XCTAssertTrue(candidate.allowed)
        XCTAssertFalse(candidate.productionWideCanonicalReadsEnabled)
    }

    func testLifecycleReplayRemoteNewerWithCleanSemanticParityNormalizesCandidateReady() {
        let remoteNewer = canonicalDiagnostics(
            remoteObservationCount: 1,
            result: .remoteNewerCandidate,
            recommendation: "manual_review_remote_candidate",
            countParity: true,
            statusParity: true,
            localUpdatedAt: Date(timeIntervalSinceReferenceDate: 10_600),
            remoteUpdatedAt: Date(timeIntervalSinceReferenceDate: 12_000)
        )

        let normalized = AppState.normalizeSelectedSessionLifecyclePostReplayRemoteNewerDiagnostics(
            remoteNewer,
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            lifecycleReplayExecutedEntityCount: 1,
            lifecycleReplayFailedEntityCount: 0,
            lifecycleReplayRemoteNewerConflictCount: 0
        )
        let report = AppState.makeNormalizedParityGapReport(canonicalDiagnostics: normalized)
        let backfillPlan = AppState.makeNormalizedBackfillReplayPlan(
            canonicalDiagnostics: normalized,
            parityReport: report
        )
        let candidate = AppState.makeCanonicalReadCandidateDiagnostics(
            configuration: AppState.CanonicalReadCandidateConfiguration(
                enabled: true,
                orgAllowlist: [orgID],
                propertyAllowlist: [propertyID],
                sessionAllowlist: [sessionID],
                parityCompletenessThreshold: 0.95,
                mediaRecoveryConfidenceThreshold: 0.95
            ),
            targetClassification: .approvedProductionValidation,
            canonicalDiagnostics: normalized,
            parityReport: report,
            productionValidationEvidenceReady: true
        )
        let overlay = AppState.buildCanonicalCandidateOverlayTestOnly(
            targetClassification: .approvedProductionValidation,
            canonicalDiagnostics: normalized,
            parityReport: report,
            candidateDiagnostics: candidate,
            productionValidationEvidenceReady: true
        )
        let comparison = AppState.makeCanonicalCandidateOverlayComparison(
            canonicalDiagnostics: normalized,
            overlayResult: overlay,
            parityReport: report
        )

        XCTAssertEqual(normalized.result, .remoteMatchesLocal)
        XCTAssertEqual(normalized.canonicalRecommendation, "remote_candidate_after_replay_validation")
        XCTAssertNil(normalized.blockedReason)
        XCTAssertEqual(backfillPlan.remoteNewerConflictCount, 0)
        XCTAssertTrue(candidate.allowed)
        XCTAssertNil(candidate.blockedReason)
        XCTAssertTrue(overlay.allowed)
        XCTAssertEqual(comparison.result, .candidateMatchesLocal)
    }

    func testRemoteNewerWithoutVerifiedLifecycleReplayRemainsBlocked() {
        let remoteNewer = canonicalDiagnostics(
            remoteObservationCount: 1,
            result: .remoteNewerCandidate,
            recommendation: "manual_review_remote_candidate",
            countParity: true,
            localUpdatedAt: Date(timeIntervalSinceReferenceDate: 10_600),
            remoteUpdatedAt: Date(timeIntervalSinceReferenceDate: 12_000)
        )

        let normalized = AppState.normalizeSelectedSessionLifecyclePostReplayRemoteNewerDiagnostics(
            remoteNewer,
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            lifecycleReplayExecutedEntityCount: 0,
            lifecycleReplayFailedEntityCount: 0,
            lifecycleReplayRemoteNewerConflictCount: 0
        )
        let report = AppState.makeNormalizedParityGapReport(canonicalDiagnostics: normalized)
        let candidate = AppState.makeCanonicalReadCandidateDiagnostics(
            configuration: AppState.CanonicalReadCandidateConfiguration(
                enabled: true,
                orgAllowlist: [orgID],
                propertyAllowlist: [propertyID],
                sessionAllowlist: [sessionID],
                parityCompletenessThreshold: 0.95,
                mediaRecoveryConfidenceThreshold: 0.95
            ),
            targetClassification: .approvedProductionValidation,
            canonicalDiagnostics: normalized,
            parityReport: report,
            productionValidationEvidenceReady: true
        )

        XCTAssertEqual(normalized.result, .remoteNewerCandidate)
        XCTAssertFalse(candidate.allowed)
        XCTAssertTrue(candidate.blockedReason?.contains("remote_newer_conflict") == true)
    }

    func testLifecycleReplayRemoteNewerWithStatusMismatchRemainsBlocked() {
        let remoteNewer = canonicalDiagnostics(
            remoteObservationCount: 1,
            result: .remoteNewerCandidate,
            recommendation: "manual_review_remote_candidate",
            countParity: true,
            statusParity: false,
            localStatus: Session.Status.completed.rawValue,
            remoteStatus: Session.Status.draft.rawValue,
            localUpdatedAt: Date(timeIntervalSinceReferenceDate: 10_600),
            remoteUpdatedAt: Date(timeIntervalSinceReferenceDate: 12_000)
        )

        let normalized = AppState.normalizeSelectedSessionLifecyclePostReplayRemoteNewerDiagnostics(
            remoteNewer,
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            lifecycleReplayExecutedEntityCount: 1,
            lifecycleReplayFailedEntityCount: 0,
            lifecycleReplayRemoteNewerConflictCount: 0
        )

        XCTAssertEqual(normalized.result, .remoteNewerCandidate)
        XCTAssertEqual(normalized.statusParity, false)
    }

    func testLifecycleReplayRemoteNewerWithCountMismatchRemainsBlocked() {
        let remoteNewer = canonicalDiagnostics(
            remoteObservationCount: 2,
            result: .remoteNewerCandidate,
            recommendation: "manual_review_remote_candidate",
            countParity: false,
            localIssueObservationCount: 1,
            localUpdatedAt: Date(timeIntervalSinceReferenceDate: 10_600),
            remoteUpdatedAt: Date(timeIntervalSinceReferenceDate: 12_000)
        )

        let normalized = AppState.normalizeSelectedSessionLifecyclePostReplayRemoteNewerDiagnostics(
            remoteNewer,
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            lifecycleReplayExecutedEntityCount: 1,
            lifecycleReplayFailedEntityCount: 0,
            lifecycleReplayRemoteNewerConflictCount: 0
        )

        XCTAssertEqual(normalized.result, .remoteNewerCandidate)
        XCTAssertEqual(normalized.countParity, false)
    }

    func testLifecycleReplayRemoteNewerWithMissingChildRemainsBlocked() {
        let remoteNewer = canonicalDiagnostics(
            remoteObservationCount: 0,
            result: .remoteNewerCandidate,
            recommendation: "manual_review_remote_candidate",
            countParity: false,
            localIssueObservationCount: 1,
            localUpdatedAt: Date(timeIntervalSinceReferenceDate: 10_600),
            remoteUpdatedAt: Date(timeIntervalSinceReferenceDate: 12_000)
        )

        let normalized = AppState.normalizeSelectedSessionLifecyclePostReplayRemoteNewerDiagnostics(
            remoteNewer,
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            lifecycleReplayExecutedEntityCount: 1,
            lifecycleReplayFailedEntityCount: 0,
            lifecycleReplayRemoteNewerConflictCount: 0
        )
        let report = AppState.makeNormalizedParityGapReport(canonicalDiagnostics: normalized)

        XCTAssertEqual(normalized.result, .remoteNewerCandidate)
        XCTAssertEqual(report.missingChildCount, 1)
    }

    func testLifecycleReplayRemoteNewerWithWrongScopeRemainsBlocked() {
        let wrongPropertyID = UUID(uuidString: "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa")!
        let remoteNewer = canonicalDiagnostics(
            remoteObservationCount: 1,
            result: .remoteNewerCandidate,
            recommendation: "manual_review_remote_candidate",
            countParity: true,
            propertyID: wrongPropertyID,
            localUpdatedAt: Date(timeIntervalSinceReferenceDate: 10_600),
            remoteUpdatedAt: Date(timeIntervalSinceReferenceDate: 12_000)
        )

        let normalized = AppState.normalizeSelectedSessionLifecyclePostReplayRemoteNewerDiagnostics(
            remoteNewer,
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            lifecycleReplayExecutedEntityCount: 1,
            lifecycleReplayFailedEntityCount: 0,
            lifecycleReplayRemoteNewerConflictCount: 0
        )

        XCTAssertEqual(normalized.result, .remoteNewerCandidate)
        XCTAssertEqual(normalized.propertyID, wrongPropertyID)
    }

    func testObservationLineageReplaySingleSessionIssuePlansObservationAndUpdate() async {
        let plan = lineagePlan()

        XCTAssertTrue(plan.allowed)
        XCTAssertEqual(plan.attemptedObservationCount, 1)
        XCTAssertEqual(plan.observationRowsToInsert.count, 1)
        XCTAssertEqual(plan.updateRowsToInsert.count, 1)
        XCTAssertEqual(plan.observationRowsToInsert.first?.id, issueID)
        XCTAssertEqual(plan.updateRowsToInsert.first?.observationID, issueID)
        XCTAssertEqual(plan.updateRowsToInsert.first?.sessionID, sessionID)

        let result = await AppState.executeNormalizedObservationLineageReplayTestOnly(
            plan: plan,
            targetClassification: .approvedStaging
        ) { plan in
            AppState.NormalizedObservationLineageReplayWriteSummary(
                insertedObservationCount: plan.observationRowsToInsert.count,
                insertedUpdateCount: plan.updateRowsToInsert.count,
                message: "observation_lineage_replayed"
            )
        }

        XCTAssertEqual(result.upsertedCount, 2)
        XCTAssertEqual(result.failedCount, 0)
        XCTAssertTrue(result.message.contains("planned_observations=1"))
        XCTAssertTrue(result.message.contains("planned_updates=1"))
        XCTAssertTrue(result.message.contains("executed_observations=1"))
        XCTAssertTrue(result.message.contains("executed_updates=1"))
    }

    func testObservationLineageReplayCarriedForwardIssueReusesPersistentObservationAndInsertsSessionUpdate() {
        let session1ID = UUID(uuidString: "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa")!
        var carriedForwardMetadata = metadata()
        carriedForwardMetadata.shots[0].captureKind = "reference"
        carriedForwardMetadata.issues[0].firstSeenAt = Date(timeIntervalSinceReferenceDate: 9_000)
        let existingSession1Observation = AppState.CanonicalReadRemoteObservationRow(
            id: issueID,
            orgID: orgID,
            propertyID: propertyID,
            sessionID: session1ID,
            status: "active",
            updatedAt: Date(timeIntervalSinceReferenceDate: 9_500),
            deletedAt: nil
        )

        let plan = lineagePlan(
            metadata: carriedForwardMetadata,
            remoteObservations: [existingSession1Observation]
        )

        XCTAssertTrue(plan.allowed)
        XCTAssertNil(plan.blockedReason)
        XCTAssertEqual(plan.observationRowsToInsert.count, 0)
        XCTAssertEqual(plan.observationRowsToUpdate.count, 0)
        XCTAssertEqual(plan.updateRowsToInsert.count, 1)
        XCTAssertEqual(plan.updateRowsToInsert.first?.updateType, "carried_forward")
        XCTAssertEqual(plan.updateRowsToInsert.first?.sessionID, sessionID)
        XCTAssertEqual(plan.existingObservationSkippedCount, 1)
    }

    func testObservationLineageDuplicateSamePropertyDifferentSessionIsIdempotent() {
        let rows = lineageRows()
        let session1ID = UUID(uuidString: "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa")!
        let existingSession1Observation = AppState.CanonicalReadRemoteObservationRow(
            id: issueID,
            orgID: orgID,
            propertyID: propertyID,
            sessionID: session1ID,
            status: "active",
            updatedAt: rows.observations[0].updatedAt,
            deletedAt: nil
        )

        let resolution = AppState.normalizedObservationLineageInsertDuplicateResolution(
            row: rows.observations[0],
            remoteObservations: [existingSession1Observation]
        )

        XCTAssertEqual(resolution, .idempotentExisting)
    }

    func testObservationLineageReplayNewSessionIssueInsertsObservationAndUpdate() {
        let newIssueID = UUID(uuidString: "77777777-7777-7777-7777-777777777777")!
        let newShotID = UUID(uuidString: "88888888-8888-8888-8888-888888888888")!
        var session2Metadata = metadata()
        session2Metadata.issues[0] = IssueMetadata(
            issueID: newIssueID,
            issueStatus: "active",
            currentReason: "New Session 2 issue",
            firstSeenAt: Date(timeIntervalSinceReferenceDate: 10_150),
            lastSeenAt: Date(timeIntervalSinceReferenceDate: 10_300),
            lastCaptureSessionId: sessionID,
            detailNote: "New issue should create lineage",
            shotKey: "a|north|window|1"
        )
        session2Metadata.shots[0] = ShotMetadata(
            shotID: newShotID,
            propertyID: propertyID,
            sessionID: sessionID,
            createdAt: Date(timeIntervalSinceReferenceDate: 10_150),
            updatedAt: Date(timeIntervalSinceReferenceDate: 10_300),
            building: "A",
            elevation: "North",
            detailType: "Window",
            angleIndex: 1,
            priority: "Medium",
            shotKey: "a|north|window|1",
            isGuided: false,
            isFlagged: true,
            issueID: newIssueID,
            issueStatus: "active",
            captureKind: "captured",
            firstCaptureKind: "captured",
            noteText: "Window issue",
            noteCategory: nil,
            originalFilename: "window.jpg",
            originalRelativePath: "Originals/window.jpg",
            originalByteSize: 12,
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

        let plan = lineagePlan(metadata: session2Metadata)

        XCTAssertTrue(plan.allowed)
        XCTAssertEqual(plan.observationRowsToInsert.map(\.id), [newIssueID])
        XCTAssertEqual(plan.updateRowsToInsert.count, 1)
        XCTAssertEqual(plan.updateRowsToInsert.first?.observationID, newIssueID)
        XCTAssertEqual(plan.updateRowsToInsert.first?.shotID, newShotID)
    }

    func testObservationLineageReplayRerunIsIdempotent() {
        let rows = lineageRows()
        let existingObservation = AppState.CanonicalReadRemoteObservationRow(
            id: issueID,
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            status: "active",
            updatedAt: rows.observations[0].updatedAt,
            deletedAt: nil
        )
        let existingUpdate = remoteObservationUpdate(from: rows.updates[0])

        let plan = lineagePlan(
            remoteObservations: [existingObservation],
            remoteObservationUpdates: [existingUpdate]
        )

        XCTAssertTrue(plan.allowed)
        XCTAssertEqual(plan.observationRowsToInsert.count, 0)
        XCTAssertEqual(plan.observationRowsToUpdate.count, 0)
        XCTAssertEqual(plan.updateRowsToInsert.count, 0)
        XCTAssertEqual(plan.existingObservationSkippedCount, 1)
        XCTAssertEqual(plan.existingUpdateSkippedCount, 1)
    }

    func testObservationLineageReplayNaturalKeyUpdateWithNonDeterministicIDIsIdempotent() {
        let rows = lineageRows()
        let existingObservation = AppState.CanonicalReadRemoteObservationRow(
            id: issueID,
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            status: "active",
            updatedAt: rows.observations[0].updatedAt,
            deletedAt: nil
        )
        let backfilledUpdateID = UUID(uuidString: "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee")!
        let existingUpdate = remoteObservationUpdate(
            from: rows.updates[0],
            id: backfilledUpdateID
        )

        let plan = lineagePlan(
            remoteObservations: [existingObservation],
            remoteObservationUpdates: [existingUpdate]
        )

        XCTAssertTrue(plan.allowed)
        XCTAssertEqual(plan.updateRowsToInsert.count, 0)
        XCTAssertEqual(plan.existingUpdateSkippedCount, 1)
        XCTAssertEqual(
            AppState.normalizedObservationUpdateReplayDuplicateResolution(
                row: rows.updates[0],
                remoteObservationUpdates: [existingUpdate]
            ),
            .idempotentExisting
        )
    }

    func testObservationLineageReplayNaturalKeyNewerRemoteUpdateIsPreserved() {
        let rows = lineageRows()
        let existingObservation = AppState.CanonicalReadRemoteObservationRow(
            id: issueID,
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            status: "active",
            updatedAt: rows.observations[0].updatedAt,
            deletedAt: nil
        )
        let existingUpdate = remoteObservationUpdate(
            from: rows.updates[0],
            id: UUID(uuidString: "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee")!,
            updatedAt: Date(timeIntervalSinceReferenceDate: 12_000)
        )

        let plan = lineagePlan(
            remoteObservations: [existingObservation],
            remoteObservationUpdates: [existingUpdate]
        )

        XCTAssertTrue(plan.allowed)
        XCTAssertEqual(plan.updateRowsToInsert.count, 0)
        XCTAssertEqual(plan.newerRemoteSkippedCount, 1)
        XCTAssertEqual(
            AppState.normalizedObservationUpdateReplayDuplicateResolution(
                row: rows.updates[0],
                remoteObservationUpdates: [existingUpdate]
            ),
            .newerRemotePreserved
        )
    }

    func testObservationLineageReplayNaturalKeyWrongParentUpdateBlocks() {
        let rows = lineageRows()
        let existingObservation = AppState.CanonicalReadRemoteObservationRow(
            id: issueID,
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            status: "active",
            updatedAt: rows.observations[0].updatedAt,
            deletedAt: nil
        )
        let wrongPropertyID = UUID(uuidString: "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa")!
        let existingUpdate = remoteObservationUpdate(
            from: rows.updates[0],
            id: UUID(uuidString: "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee")!,
            propertyID: wrongPropertyID
        )

        let plan = lineagePlan(
            remoteObservations: [existingObservation],
            remoteObservationUpdates: [existingUpdate]
        )

        XCTAssertFalse(plan.allowed)
        XCTAssertEqual(plan.blockedReason, "remote_observation_update_parent_mismatch")
        XCTAssertEqual(plan.failedCount, 1)
        XCTAssertEqual(
            AppState.normalizedObservationUpdateReplayDuplicateResolution(
                row: rows.updates[0],
                remoteObservationUpdates: [existingUpdate]
            ),
            .conflict("remote_observation_update_parent_mismatch")
        )
    }

    func testObservationLineageDuplicateRecoveryResolvesNaturalKeyUpdate() {
        let rows = lineageRows()
        let backfilledUpdate = remoteObservationUpdate(
            from: rows.updates[0],
            id: UUID(uuidString: "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee")!
        )

        let match = AppState.matchingObservationUpdateReplayRow(
            for: rows.updates[0],
            remoteObservationUpdates: [backfilledUpdate]
        )

        XCTAssertEqual(match?.id, backfilledUpdate.id)
        XCTAssertNotEqual(match?.id, rows.updates[0].id)
        XCTAssertEqual(
            AppState.normalizedObservationUpdateReplayDuplicateResolution(
                row: rows.updates[0],
                remoteObservationUpdates: [backfilledUpdate]
            ),
            .idempotentExisting
        )
    }

    func testObservationLineageReplayWrongOrgOrPropertyExistingObservationBlocks() {
        let wrongPropertyID = UUID(uuidString: "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa")!
        let wrongObservation = AppState.CanonicalReadRemoteObservationRow(
            id: issueID,
            orgID: orgID,
            propertyID: wrongPropertyID,
            sessionID: sessionID,
            status: "active",
            updatedAt: Date(timeIntervalSinceReferenceDate: 10_200),
            deletedAt: nil
        )

        let plan = lineagePlan(remoteObservations: [wrongObservation])

        XCTAssertFalse(plan.allowed)
        XCTAssertEqual(plan.blockedReason, "remote_observation_parent_mismatch")
        XCTAssertEqual(plan.failedCount, 1)
        XCTAssertEqual(plan.observationRowsToInsert.count, 0)
    }

    func testObservationLineageReplayWrongParentExistingUpdateBlocks() {
        let rows = lineageRows()
        let existingObservation = AppState.CanonicalReadRemoteObservationRow(
            id: issueID,
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            status: "active",
            updatedAt: rows.observations[0].updatedAt,
            deletedAt: nil
        )
        let wrongSessionID = UUID(uuidString: "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa")!
        let wrongUpdate = remoteObservationUpdate(
            from: rows.updates[0],
            sessionID: wrongSessionID
        )

        let plan = lineagePlan(
            remoteObservations: [existingObservation],
            remoteObservationUpdates: [wrongUpdate]
        )

        XCTAssertFalse(plan.allowed)
        XCTAssertEqual(plan.blockedReason, "remote_observation_update_parent_mismatch")
        XCTAssertEqual(plan.failedCount, 1)
    }

    func testObservationLineageReplayNewerRemoteObservationAndUpdateArePreserved() {
        let rows = lineageRows()
        let newerObservation = AppState.CanonicalReadRemoteObservationRow(
            id: issueID,
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            status: "active",
            updatedAt: Date(timeIntervalSinceReferenceDate: 12_000),
            deletedAt: nil
        )
        let observationNewerPlan = lineagePlan(remoteObservations: [newerObservation])

        XCTAssertTrue(observationNewerPlan.allowed)
        XCTAssertEqual(observationNewerPlan.newerRemoteSkippedCount, 1)
        XCTAssertEqual(observationNewerPlan.observationRowsToInsert.count, 0)

        let existingObservation = AppState.CanonicalReadRemoteObservationRow(
            id: issueID,
            orgID: orgID,
            propertyID: propertyID,
            sessionID: sessionID,
            status: "active",
            updatedAt: rows.observations[0].updatedAt,
            deletedAt: nil
        )
        let newerUpdate = remoteObservationUpdate(
            from: rows.updates[0],
            updatedAt: Date(timeIntervalSinceReferenceDate: 12_000)
        )
        let updateNewerPlan = lineagePlan(
            remoteObservations: [existingObservation],
            remoteObservationUpdates: [newerUpdate]
        )

        XCTAssertTrue(updateNewerPlan.allowed)
        XCTAssertEqual(updateNewerPlan.newerRemoteSkippedCount, 1)
        XCTAssertEqual(updateNewerPlan.updateRowsToInsert.count, 0)
    }

    func testObservationReplayHasNoActivationReadSwitchOrUnrelatedMutationSideEffects() async {
        var unrelatedRows = [
            AppState.CanonicalReadRemoteObservationRow(
                id: UUID(),
                orgID: orgID,
                sessionID: UUID(uuidString: "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa")!,
                updatedAt: Date(timeIntervalSinceReferenceDate: 10_000),
                deletedAt: nil
            )
        ]
        let plan = replayPlan()
        let unrelatedBefore = unrelatedRows

        let result = await AppState.executeNormalizedObservationReplayTestOnly(
            plan: plan,
            targetClassification: .approvedProductionValidation
        ) { rows in
            unrelatedRows.append(contentsOf: rows.map {
                AppState.CanonicalReadRemoteObservationRow(
                    id: $0.id,
                    orgID: $0.orgID,
                    sessionID: $0.sessionID,
                    updatedAt: $0.updatedAt,
                    deletedAt: nil
                )
            })
            return rows.count
        }

        XCTAssertEqual(result.kind, .observation)
        XCTAssertEqual(result.upsertedCount, 1)
        XCTAssertEqual(unrelatedRows.first, unrelatedBefore.first)
        XCTAssertTrue(plan.noBehaviorChangedText.contains("does not write shots or media"))
        XCTAssertTrue(plan.noBehaviorChangedText.contains("switch canonical reads"))
        XCTAssertTrue(plan.noBehaviorChangedText.contains("activate candidates"))
    }

    func testPhase2C28ObservationLineageMigrationIsAdditiveSchemaOnlySlice() throws {
        let testFileURL = URL(fileURLWithPath: #filePath)
        let repoRoot = testFileURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let migrationURL = repoRoot
            .appendingPathComponent("supabase/migrations/202606290001_phase_2c_28_observation_lineage_schema.sql")
        let sql = try String(contentsOf: migrationURL, encoding: .utf8)
        let lowercased = sql.lowercased()

        XCTAssertTrue(sql.contains("add column if not exists property_id uuid references public.properties(id)"))
        XCTAssertTrue(sql.contains("first_seen_session_id uuid references public.sessions(id)"))
        XCTAssertTrue(sql.contains("last_update_session_id uuid references public.sessions(id)"))
        XCTAssertTrue(sql.contains("resolved_session_id uuid references public.sessions(id)"))
        XCTAssertTrue(sql.contains("create table if not exists public.observation_updates"))
        XCTAssertTrue(sql.contains("insert into public.observation_updates"))
        XCTAssertTrue(sql.contains("from public.observations observation_row"))
        XCTAssertTrue(sql.contains("hydrate_observation_lineage_defaults"))
        XCTAssertTrue(sql.contains("observation_lineage_scope_valid"))
        XCTAssertTrue(sql.contains("observation_update_scope_valid"))
        XCTAssertTrue(sql.contains("observation_updates_select_member"))
        XCTAssertTrue(sql.contains("observation_updates_insert_owner_manager_field"))
        XCTAssertTrue(sql.contains("observation_updates_update_owner_manager_field"))
        XCTAssertTrue(sql.contains("idx_observation_updates_session_active"))
        XCTAssertTrue(sql.contains("idx_observation_updates_observation_created"))
        XCTAssertTrue(sql.contains("idx_observation_updates_property_session_active"))
        XCTAssertTrue(sql.contains("join public.sessions session_row\n          on session_row.id = observation_row.session_id"))
        XCTAssertTrue(sql.contains("and session_row.deleted_at is null"))
        XCTAssertTrue(sql.contains("and session_row.property_id = observation_row.property_id"))
        XCTAssertFalse(sql.contains("and public.has_property_access(target_org_id, observation_row.property_id)"))
        XCTAssertTrue(sql.contains("target_shot_id uuid"))
        XCTAssertTrue(sql.contains("public.has_observation_update_access(org_id, property_id, session_id, observation_id, shot_id)"))
        XCTAssertFalse(sql.contains("target_session_id,\n            null"))
        let updatePreflight = try XCTUnwrap(sql.range(
            of: "legacy observation would produce an invalid observation_update parent scope"
        ))
        let updateBackfill = try XCTUnwrap(sql.range(of: "insert into public.observation_updates"))
        let updateValidation = try XCTUnwrap(sql.range(of: "validate constraint observation_updates_scope_check"))
        XCTAssertLessThan(updatePreflight.lowerBound, updateBackfill.lowerBound)
        XCTAssertLessThan(updateBackfill.lowerBound, updateValidation.lowerBound)
        XCTAssertFalse(lowercased.contains("alter column session_id drop not null"))
        XCTAssertFalse(lowercased.contains("drop column session_id"))
        XCTAssertFalse(lowercased.contains("drop table public.observations"))
    }

    private func canonicalDiagnostics(
        remoteObservationCount: Int,
        result: AppState.CanonicalReadDiagnosticResult,
        recommendation: String,
        countParity: Bool,
        statusParity: Bool = true,
        parentOrgConsistent: Bool = true,
        parentPropertyConsistent: Bool = true,
        localStatus: String = Session.Status.completed.rawValue,
        remoteStatus: String = Session.Status.completed.rawValue,
        propertyID: UUID? = nil,
        sessionID: UUID? = nil,
        orgID: UUID? = nil,
        localShotCount: Int = 10,
        remoteShotCount: Int = 10,
        localIssueObservationCount: Int = 1,
        localUpdatedAt: Date = Date(timeIntervalSinceReferenceDate: 11_900),
        remoteUpdatedAt: Date = Date(timeIntervalSinceReferenceDate: 11_900),
        blockedReason: String? = nil
    ) -> AppState.CanonicalReadDiagnosticsResult {
        let effectivePropertyID = propertyID ?? self.propertyID
        let effectiveSessionID = sessionID ?? self.sessionID
        let effectiveOrgID = orgID ?? self.orgID
        var diagnostics = AppState.CanonicalReadDiagnosticsResult(
            checkedAt: Date(timeIntervalSinceReferenceDate: 12_000),
            propertyID: effectivePropertyID,
            sessionID: effectiveSessionID,
            activeOrganizationID: effectiveOrgID,
            verifiedOrganizationID: effectiveOrgID,
            result: result,
            remotePropertyFound: true,
            remoteSessionFound: true,
            localPropertyFound: true,
            localSessionFound: true,
            countParity: countParity,
            statusParity: statusParity,
            parentOrgConsistent: parentOrgConsistent,
            parentPropertyConsistent: parentPropertyConsistent,
            localShotCount: localShotCount,
            remoteShotCount: remoteShotCount,
            localIssueObservationCount: localIssueObservationCount,
            remoteIssueObservationCount: remoteObservationCount,
            localGuidedCount: 0,
            remoteGuidedCount: nil,
            localUpdatedAt: localUpdatedAt,
            remoteUpdatedAt: remoteUpdatedAt,
            remoteRevision: 1,
            remoteFreshnessAgeSeconds: 100,
            canonicalRecommendation: recommendation,
            blockedReason: blockedReason ?? (result == .divergentConflict ? "remote_rows_diverge_from_local_counts_or_status" : nil),
            noBehaviorChangedText: "read only"
        )
        diagnostics.localSessionStatus = localStatus
        diagnostics.remoteSessionStatus = remoteStatus
        return diagnostics
    }
}
