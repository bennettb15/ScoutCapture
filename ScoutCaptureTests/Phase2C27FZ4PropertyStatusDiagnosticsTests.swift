import XCTest
@testable import ScoutCapture

@MainActor
final class Phase2C27FZ4PropertyStatusDiagnosticsTests: XCTestCase {
    func testReasonAdjustmentPreservesEveryIssueStatusAndPhotoProvenance() {
        for status: Observation.Status in [.active, .pendingReview, .resolved, .resolutionRequired] {
            let photo = Shot(id: UUID(), capturedAt: Date(), imageLocalIdentifier: "original.jpg", note: "Original wording")
            let captureSession = UUID()
            var issue = Observation(
                propertyID: UUID(), sessionID: captureSession, statement: "Original wording",
                status: status, linkedShotID: photo.id, resolutionPhotoRef: "resolution.jpg",
                resolutionStatement: "Resolved statement", updatedInSessionID: captureSession,
                resolvedInSessionID: captureSession, currentReason: "Original wording", shots: [photo]
            )
            let identity = issue.id
            XCTAssertTrue(issue.updateCurrentReason(" Updated wording ", sessionID: UUID()))
            XCTAssertEqual(issue.id, identity)
            XCTAssertEqual(issue.status, status)
            XCTAssertEqual(issue.linkedShotID, photo.id)
            XCTAssertEqual(issue.updatedInSessionID, captureSession)
            XCTAssertEqual(issue.resolvedInSessionID, captureSession)
            XCTAssertEqual(issue.resolutionPhotoRef, "resolution.jpg")
            XCTAssertEqual(issue.resolutionStatement, "Resolved statement")
            XCTAssertEqual(issue.previousReason, "Original wording")
            XCTAssertEqual(issue.currentReason, "Updated wording")
            XCTAssertEqual(issue.shots.first?.note, "Original wording")
            XCTAssertFalse(issue.historyEvents.contains { $0.field == "status" })
            XCTAssertFalse(issue.updateCurrentReason("Updated wording", sessionID: UUID()))
            XCTAssertFalse(issue.updateCurrentReason("  ", sessionID: UUID()))
            XCTAssertEqual(issue.historyEvents.count, 1)
            XCTAssertTrue(issue.updateCurrentReason("Final wording", sessionID: UUID()))
            XCTAssertEqual(issue.previousReason, "Original wording")
            XCTAssertEqual(issue.shots.first?.note, "Original wording")
            XCTAssertEqual(issue.status, status)
        }
    }

    func testFlagControlsReasonAndFollowUpKeepOriginalMetadataAndIssueIdentity() throws {
        for captureReason in ["Updated wording", "Original wording"] {
            let fixture = try makeCutoverFixture()
            let originalSession = try seedCapturedDraft(propertyID: fixture.property.id, localStore: fixture.localStore)
            let originalMetadata = try fixture.localStore.loadSessionMetadata(propertyID: fixture.property.id, sessionID: originalSession.id)
            let originalShot = Shot(
                id: originalMetadata.shots[0].shotID, capturedAt: Date(),
                imageLocalIdentifier: "original.jpg", note: "Original wording"
            )
            var issue = Observation(
                propertyID: fixture.property.id, sessionID: originalSession.id,
                statement: "Original wording", status: .active, linkedShotID: originalShot.id,
                priority: "Medium", trade: "Masonry",
                currentReason: "Original wording", shots: [originalShot]
            )
            _ = try fixture.localStore.createObservation(issue)
            _ = try fixture.localStore.syncFlaggedObservationUpdateToSessionMetadata(
                propertyID: fixture.property.id, sessionID: originalSession.id,
                observation: issue, shotID: originalShot.id, trade: nil, activeCaptureKind: "captured"
            )
            let followUpSession = try seedCapturedDraft(propertyID: fixture.property.id, localStore: fixture.localStore)
            XCTAssertTrue(fixture.appState.updateFlagDetails(
                propertyID: fixture.property.id, observationID: issue.id,
                sessionID: followUpSession.id, reason: captureReason,
                priority: "High", trade: "Roofing"
            ))
            issue = try XCTUnwrap(fixture.localStore.fetchObservations(propertyID: fixture.property.id).first { $0.id == issue.id })
            XCTAssertEqual(issue.status, .active)
            XCTAssertEqual(issue.linkedShotID, originalShot.id)
            XCTAssertEqual(issue.priority, "High")
            XCTAssertEqual(issue.trade, "Roofing")
            let followUpMetadata = try fixture.localStore.loadSessionMetadata(propertyID: fixture.property.id, sessionID: followUpSession.id)
            let followUpShot = Shot(
                id: followUpMetadata.shots[0].shotID, capturedAt: Date(),
                imageLocalIdentifier: "followup.jpg", note: issue.currentReason
            )
            issue.shots.append(followUpShot)
            _ = try fixture.localStore.updateObservation(issue)
            XCTAssertTrue(fixture.appState.fastRuntimeApplyFlaggedObservationUpdateAfterCapture(
                propertyID: fixture.property.id, sessionID: followUpSession.id,
                observationID: issue.id, shotID: followUpShot.id
            ))
            let confirmed = try XCTUnwrap(fixture.localStore.fetchObservations(propertyID: fixture.property.id).first { $0.id == issue.id })
            _ = try fixture.localStore.syncFlaggedObservationUpdateToSessionMetadata(
                propertyID: fixture.property.id, sessionID: followUpSession.id,
                observation: confirmed, shotID: followUpShot.id, trade: nil, activeCaptureKind: "follow_up_capture"
            )
            let old = try fixture.localStore.loadSessionMetadata(propertyID: fixture.property.id, sessionID: originalSession.id)
            let new = try fixture.localStore.loadSessionMetadata(propertyID: fixture.property.id, sessionID: followUpSession.id)
            XCTAssertEqual(old.shots[0].noteText, "Original wording")
            XCTAssertEqual(new.shots[0].noteText, captureReason)
            XCTAssertEqual(old.shots[0].issueID, issue.id)
            XCTAssertEqual(new.shots[0].issueID, issue.id)
            XCTAssertEqual(confirmed.shots.first { $0.id == originalShot.id }?.note, "Original wording")
            XCTAssertEqual(confirmed.shots.first { $0.id == followUpShot.id }?.note, captureReason)
            XCTAssertEqual(confirmed.previousReason, captureReason == "Original wording" ? nil : "Original wording")
            XCTAssertEqual(confirmed.status, .active)
        }
    }

    func testHistoricalDisplayCacheSurvivesUploadedOriginalPruning() throws {
        let fixture = try makeCutoverFixture()
        let session = try seedCapturedDraft(propertyID: fixture.property.id, localStore: fixture.localStore)
        var metadata = try fixture.localStore.loadSessionMetadata(propertyID: fixture.property.id, sessionID: session.id)
        metadata.shots[0].storageBucket = "originals"
        metadata.shots[0].storagePath = "test/draft.jpg"
        metadata.shots[0].uploadState = "uploaded"
        try fixture.localStore.saveSessionMetadataAtomically(
            propertyID: fixture.property.id, sessionID: session.id, metadata: metadata
        )
        let cached = StorageRoot.galleryMediaCacheURL(
            propertyID: fixture.property.id, sessionID: session.id,
            shotID: metadata.shots[0].shotID, filename: metadata.shots[0].originalFilename
        )
        try FileManager.default.createDirectory(at: cached.deletingLastPathComponent(), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: cached.deletingLastPathComponent()) }
        try Data([1]).write(to: cached)

        let result = LocalSessionMediaMaintenance(store: fixture.localStore).pruneUploadedSessionMediaAssets(
            propertyID: fixture.property.id, sessionID: session.id
        )
        XCTAssertEqual(result.removedFiles, 1)
        XCTAssertEqual(try Data(contentsOf: cached), Data([1]))
        XCTAssertEqual(cached, StorageRoot.galleryMediaCacheURL(
            propertyID: fixture.property.id, sessionID: session.id,
            shotID: metadata.shots[0].shotID, filename: "Originals/draft.jpg"
        ))
    }

    func testSavedLocalDraftWinsOverItsOwnOccupiedStatusButNotAnotherSession() {
        let userID = UUID()
        let sessionID = UUID()
        let record = makeStatusRecord(
            propertyID: UUID(), orgID: UUID(), status: .occupied,
            activeSessionID: sessionID, ownerUserID: userID, ownerDeviceID: "this-device"
        )
        XCTAssertTrue(AppState.savedDraftCanPresentOverPropertyStatus(
            record: record, draftSessionID: sessionID,
            currentUserID: userID, currentDeviceID: "this-device"
        ))
        XCTAssertFalse(AppState.savedDraftCanPresentOverPropertyStatus(
            record: record, draftSessionID: UUID(),
            currentUserID: userID, currentDeviceID: "this-device"
        ))
        XCTAssertFalse(AppState.savedDraftCanPresentOverPropertyStatus(
            record: record, draftSessionID: sessionID,
            currentUserID: UUID(), currentDeviceID: "this-device"
        ))
        XCTAssertFalse(AppState.savedDraftCanPresentOverPropertyStatus(
            record: record, draftSessionID: sessionID,
            currentUserID: userID, currentDeviceID: "another-device"
        ))
    }

    func testSavedLocalDraftDoesNotHidePendingExport() {
        let userID = UUID()
        let sessionID = UUID()
        let record = makeStatusRecord(
            propertyID: UUID(), orgID: UUID(), status: .pendingExport,
            pendingExportSessionID: sessionID, ownerUserID: userID, ownerDeviceID: "this-device"
        )
        XCTAssertFalse(AppState.savedDraftCanPresentOverPropertyStatus(
            record: record, draftSessionID: sessionID,
            currentUserID: userID, currentDeviceID: "this-device"
        ))
    }

    func testPropertyStatusRecordDecodesOperationalFields() throws {
        let propertyID = UUID()
        let orgID = UUID()
        let activeSessionID = UUID()
        let draftSessionID = UUID()
        let ownerUserID = UUID()
        let updatedBy = UUID()
        let json = """
        {
          "property_id": "\(propertyID.uuidString)",
          "org_id": "\(orgID.uuidString)",
          "status": "draft",
          "active_session_id": "\(activeSessionID.uuidString)",
          "draft_session_id": "\(draftSessionID.uuidString)",
          "pending_export_session_id": null,
          "last_exported_session_id": null,
          "owner_user_id": "\(ownerUserID.uuidString)",
          "owner_device_id": "device-a",
          "heartbeat_at": "2026-06-02T12:00:00Z",
          "updated_at": "2026-06-02T12:01:00Z",
          "updated_by": "\(updatedBy.uuidString)",
          "status_reason": "test:draft",
          "revision": 7
        }
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let record = try decoder.decode(
            AppState.PropertyStatusRecord.self,
            from: Data(json.utf8)
        )

        XCTAssertEqual(record.propertyID, propertyID)
        XCTAssertEqual(record.orgID, orgID)
        XCTAssertEqual(record.status, .draft)
        XCTAssertEqual(record.activeSessionID, activeSessionID)
        XCTAssertEqual(record.draftSessionID, draftSessionID)
        XCTAssertEqual(record.ownerUserID, ownerUserID)
        XCTAssertEqual(record.ownerDeviceID, "device-a")
        XCTAssertEqual(record.updatedBy, updatedBy)
        XCTAssertEqual(record.statusReason, "test:draft")
        XCTAssertEqual(record.revision, 7)
        XCTAssertTrue(record.sessionIDDiagnosticSummary.contains("draft=\(draftSessionID.uuidString)"))
    }

    func testOwnerDraftPropertyStatusMatchesDerivedDraftBadge() {
        let propertyID = UUID()
        let userID = UUID()
        let sessionID = UUID()
        let record = AppState.PropertyStatusRecord(
            propertyID: propertyID,
            orgID: UUID(),
            status: .draft,
            activeSessionID: nil,
            draftSessionID: sessionID,
            pendingExportSessionID: nil,
            lastExportedSessionID: nil,
            ownerUserID: userID,
            ownerDeviceID: "device-a",
            heartbeatAt: Date(),
            updatedAt: Date(),
            updatedBy: userID,
            statusReason: "test:draft",
            revision: 1
        )
        let derived = AppState.PropertyStatusDerivedSummary(
            draftBadgeDecision: true,
            pendingExportDecision: false,
            lockedDecision: false,
            entryBlockingDecision: "allowed_by_existing_state",
            deleteEligibilityDecision: "blocked_by_draft_badge",
            compareAnswer: AppState.PropertyStatusCompareAnswer(
                visibleBadgeState: .draft,
                draftCountIncluded: true,
                pendingExportCountIncluded: false,
                entryBlocked: false,
                deleteEligible: false
            )
        )

        let comparison = AppState.makePropertyStatusDiagnosticComparison(
            propertyID: propertyID,
            record: record,
            derivedSummary: derived,
            currentUserID: userID,
            currentDeviceID: "device-a",
            refreshElapsedMs: 12
        )

        XCTAssertTrue(comparison.rowFound)
        XCTAssertEqual(comparison.status, .draft)
        XCTAssertTrue(comparison.statusMatch)
        XCTAssertEqual(comparison.statusMismatchReason, "matched")
        XCTAssertTrue(comparison.statusMismatchCategories.isEmpty)
    }

    func testNonOwnerDraftPropertyStatusExpectsLockedNotDraft() {
        let propertyID = UUID()
        let record = AppState.PropertyStatusRecord(
            propertyID: propertyID,
            orgID: UUID(),
            status: .draft,
            activeSessionID: nil,
            draftSessionID: UUID(),
            pendingExportSessionID: nil,
            lastExportedSessionID: nil,
            ownerUserID: UUID(),
            ownerDeviceID: "device-a",
            heartbeatAt: Date(),
            updatedAt: Date(),
            updatedBy: nil,
            statusReason: "test:draft",
            revision: 2
        )
        let derived = AppState.PropertyStatusDerivedSummary(
            draftBadgeDecision: true,
            pendingExportDecision: false,
            lockedDecision: false,
            entryBlockingDecision: "allowed_by_existing_state",
            deleteEligibilityDecision: "blocked_by_draft_badge",
            compareAnswer: AppState.PropertyStatusCompareAnswer(
                visibleBadgeState: .draft,
                draftCountIncluded: true,
                pendingExportCountIncluded: false,
                entryBlocked: false,
                deleteEligible: false
            )
        )

        let comparison = AppState.makePropertyStatusDiagnosticComparison(
            propertyID: propertyID,
            record: record,
            derivedSummary: derived,
            currentUserID: UUID(),
            currentDeviceID: "device-b",
            refreshElapsedMs: 3
        )

        XCTAssertFalse(comparison.statusMatch)
        XCTAssertTrue(comparison.statusMismatchReason.contains("draft_badge expected=false actual=true"))
        XCTAssertTrue(comparison.statusMismatchReason.contains("locked expected=true actual=false"))
        XCTAssertTrue(comparison.statusMismatchCategories.contains("badge_state"))
        XCTAssertTrue(comparison.statusMismatchCategories.contains("entry_block"))
    }

    func testMissingPropertyStatusRowIsReportedAsDiagnosticMismatchOnly() {
        let derived = AppState.PropertyStatusDerivedSummary(
            draftBadgeDecision: false,
            pendingExportDecision: false,
            lockedDecision: false,
            entryBlockingDecision: "allowed_by_existing_state",
            deleteEligibilityDecision: "eligible_by_existing_badge_state"
        )

        let comparison = AppState.makePropertyStatusDiagnosticComparison(
            propertyID: UUID(),
            record: nil,
            derivedSummary: derived,
            currentUserID: UUID(),
            currentDeviceID: "device-a",
            refreshElapsedMs: 1
        )

        XCTAssertFalse(comparison.rowFound)
        XCTAssertFalse(comparison.statusMatch)
        XCTAssertEqual(comparison.statusMismatchReason, "no_property_status_row")
        XCTAssertEqual(comparison.statusMismatchCategories, ["missing_property_status"])
    }

    func testExportedPropertyStatusMatchesDerivedExportedBadge() {
        let propertyID = UUID()
        let userID = UUID()
        let record = AppState.PropertyStatusRecord(
            propertyID: propertyID,
            orgID: UUID(),
            status: .exported,
            activeSessionID: nil,
            draftSessionID: nil,
            pendingExportSessionID: nil,
            lastExportedSessionID: UUID(),
            ownerUserID: nil,
            ownerDeviceID: nil,
            heartbeatAt: nil,
            updatedAt: Date(),
            updatedBy: userID,
            statusReason: "test:exported",
            revision: 3
        )
        let derived = AppState.PropertyStatusDerivedSummary(
            draftBadgeDecision: false,
            pendingExportDecision: false,
            lockedDecision: false,
            entryBlockingDecision: "allowed_by_existing_state",
            deleteEligibilityDecision: "eligible_by_existing_state",
            compareAnswer: AppState.PropertyStatusCompareAnswer(
                visibleBadgeState: .exported,
                draftCountIncluded: false,
                pendingExportCountIncluded: false,
                entryBlocked: false,
                deleteEligible: true
            )
        )

        let comparison = AppState.makePropertyStatusDiagnosticComparison(
            propertyID: propertyID,
            record: record,
            derivedSummary: derived,
            currentUserID: userID,
            currentDeviceID: "device-a",
            refreshElapsedMs: 2
        )

        XCTAssertTrue(comparison.statusMatch)
        XCTAssertEqual(comparison.statusMismatchReason, "matched")
    }

    func testExportedPropertyStatusReportsIdleDerivedMismatchWithoutCrash() {
        let propertyID = UUID()
        let record = AppState.PropertyStatusRecord(
            propertyID: propertyID,
            orgID: UUID(),
            status: .exported,
            activeSessionID: nil,
            draftSessionID: nil,
            pendingExportSessionID: nil,
            lastExportedSessionID: UUID(),
            ownerUserID: nil,
            ownerDeviceID: nil,
            heartbeatAt: nil,
            updatedAt: Date(),
            updatedBy: nil,
            statusReason: "test:exported",
            revision: 3
        )
        let derived = AppState.PropertyStatusDerivedSummary(
            draftBadgeDecision: false,
            pendingExportDecision: false,
            lockedDecision: false,
            entryBlockingDecision: "allowed_by_existing_state",
            deleteEligibilityDecision: "eligible_by_existing_state",
            compareAnswer: AppState.PropertyStatusCompareAnswer(
                visibleBadgeState: .idle,
                draftCountIncluded: false,
                pendingExportCountIncluded: false,
                entryBlocked: false,
                deleteEligible: true
            )
        )

        let comparison = AppState.makePropertyStatusDiagnosticComparison(
            propertyID: propertyID,
            record: record,
            derivedSummary: derived,
            currentUserID: UUID(),
            currentDeviceID: "device-a",
            refreshElapsedMs: 2
        )

        XCTAssertFalse(comparison.statusMatch)
        XCTAssertTrue(comparison.statusMismatchReason.contains("badge_state expected=exported actual=idle"))
        XCTAssertEqual(comparison.statusMismatchCategories, ["badge_state"])
    }

    func testPropertyStatusCompareSummaryCountsCategories() {
        let missing = AppState.makePropertyStatusDiagnosticComparison(
            propertyID: UUID(),
            record: nil,
            derivedSummary: AppState.PropertyStatusDerivedSummary(
                draftBadgeDecision: false,
                pendingExportDecision: false,
                lockedDecision: false,
                entryBlockingDecision: "allowed_by_existing_state",
                deleteEligibilityDecision: "eligible_by_existing_state"
            ),
            currentUserID: UUID(),
            currentDeviceID: "device-a",
            refreshElapsedMs: 1
        )
        let summary = AppState.makePropertyStatusCompareSummary(comparisons: [missing])

        XCTAssertEqual(summary.comparedPropertyCount, 1)
        XCTAssertEqual(summary.matchedCount, 0)
        XCTAssertEqual(summary.mismatchCount, 1)
        XCTAssertEqual(summary.missingPropertyStatusCount, 1)
        XCTAssertEqual(summary.mismatchCategories["missing_property_status"], 1)
    }

    func testPropertyStatusOwnerDraftDrivesBadgeAndDraftCount() throws {
        let fixture = try makeCutoverFixture()
        let deviceID = fixture.appState._debugCurrentDeviceIdentifierForTests()
        let draft = try seedCapturedDraft(propertyID: fixture.property.id, localStore: fixture.localStore)
        fixture.appState._debugRefreshPropertiesLocallyForTests()
        let record = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .draft,
            draftSessionID: draft.id,
            ownerUserID: fixture.userID,
            ownerDeviceID: deviceID
        )

        fixture.appState._debugReplacePropertyStatusCacheForTests([record])

        let badge = fixture.appState.propertyCardBadgeModel(for: fixture.property.id)
        XCTAssertEqual(badge.badgeSource, "property_status")
        XCTAssertTrue(badge.showDraft)
        XCTAssertFalse(badge.showLock)
        XCTAssertFalse(badge.showPendingExport)
        XCTAssertEqual(fixture.appState.draftPropertyCount(), 1)
        XCTAssertEqual(fixture.appState.pendingExportCountAcrossProperties(), 0)
        XCTAssertEqual(fixture.appState.draftCountSource(), "property_status")
    }

    func testPropertyStatusOwnerDraftSameUserDifferentDeviceRequiresMove() throws {
        let fixture = try makeCutoverFixture()
        let draft = try seedCapturedDraft(propertyID: fixture.property.id, localStore: fixture.localStore)
        fixture.appState._debugRefreshPropertiesLocallyForTests()
        let record = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .draft,
            draftSessionID: draft.id,
            ownerUserID: fixture.userID,
            ownerDeviceID: "old-device"
        )

        fixture.appState._debugReplacePropertyStatusCacheForTests([record])

        let badge = fixture.appState.propertyCardBadgeModel(for: fixture.property.id)
        XCTAssertEqual(badge.badgeSource, "property_status")
        XCTAssertFalse(badge.showDraft)
        XCTAssertTrue(badge.showLock)
        XCTAssertEqual(fixture.appState.draftPropertyCount(), 0)

        let preflight = fixture.appState.evaluatePropertyStatusEntryPreflight(propertyID: fixture.property.id)
        XCTAssertEqual(preflight?.decision, "block")
        XCTAssertEqual(preflight?.reason, "draft_owned_by_other_actor")
        XCTAssertEqual(preflight?.block?.blockContext, "draft")
    }

    func testPropertyStatusOwnerDraftForKnownEmptyLocalSessionShowsCloudDraftBadge() throws {
        let fixture = try makeCutoverFixture()
        let emptySession = try fixture.localStore.upsertSession(
            Session(
                id: UUID(),
                propertyID: fixture.property.id,
                startedAt: Date(timeIntervalSinceReferenceDate: 100),
                status: .draft,
                endedAt: nil,
                exportedAt: nil,
                isSealed: false
            )
        )
        try fixture.localStore.ensureSessionMetadata(for: emptySession)
        fixture.appState._debugRefreshPropertiesLocallyForTests()
        let record = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .draft,
            draftSessionID: emptySession.id,
            ownerUserID: fixture.userID,
            ownerDeviceID: fixture.appState._debugCurrentDeviceIdentifierForTests()
        )

        fixture.appState._debugReplacePropertyStatusCacheForTests([record])

        let badge = fixture.appState.propertyCardBadgeModel(for: fixture.property.id)
        XCTAssertEqual(badge.badgeSource, "property_status")
        XCTAssertTrue(badge.showDraft)
        XCTAssertFalse(badge.showLock)
        XCTAssertFalse(badge.showPendingExport)
        XCTAssertEqual(fixture.appState.draftPropertyCount(), 1)
    }

    func testPropertyStatusNonOwnerDraftDrivesLockedBadgeOnly() throws {
        let fixture = try makeCutoverFixture()
        let record = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .draft,
            draftSessionID: UUID(),
            ownerUserID: UUID(),
            ownerDeviceID: "other-device"
        )

        fixture.appState._debugReplacePropertyStatusCacheForTests([record])

        let badge = fixture.appState.propertyCardBadgeModel(for: fixture.property.id)
        XCTAssertEqual(badge.badgeSource, "property_status")
        XCTAssertTrue(badge.showLock)
        XCTAssertFalse(badge.showDraft)
        XCTAssertFalse(badge.showPendingExport)
        XCTAssertEqual(fixture.appState.draftPropertyCount(), 0)
        XCTAssertEqual(fixture.appState.pendingExportCountAcrossProperties(), 0)
    }

    func testPropertyStatusPendingExportDrivesBadgeAndPendingCount() throws {
        let fixture = try makeCutoverFixture()
        let record = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .pendingExport,
            pendingExportSessionID: UUID(),
            ownerUserID: fixture.userID,
            ownerDeviceID: fixture.appState._debugCurrentDeviceIdentifierForTests()
        )

        fixture.appState._debugReplacePropertyStatusCacheForTests([record])

        let badge = fixture.appState.propertyCardBadgeModel(for: fixture.property.id)
        XCTAssertEqual(badge.badgeSource, "property_status")
        XCTAssertFalse(badge.showDraft)
        XCTAssertFalse(badge.showLock)
        XCTAssertTrue(badge.showPendingExport)
        XCTAssertEqual(fixture.appState.draftPropertyCount(), 0)
        XCTAssertEqual(fixture.appState.pendingExportCountAcrossProperties(), 1)
        XCTAssertEqual(fixture.appState.pendingExportCountSource(), "property_status")
    }

    func testLocalOriginPendingExportDoesNotLockOriginatingDevice() throws {
        let fixture = try makeCutoverFixture()
        let session = try seedCapturedPendingExportSession(
            propertyID: fixture.property.id,
            localStore: fixture.localStore
        )
        fixture.appState.refreshPropertySessionState(propertyID: fixture.property.id)
        let record = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .pendingExport,
            pendingExportSessionID: session.id,
            ownerUserID: fixture.userID,
            ownerDeviceID: fixture.appState._debugCurrentDeviceIdentifierForTests()
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([record])

        let badge = fixture.appState.propertyCardBadgeModel(for: fixture.property.id)
        let entry = fixture.appState.evaluatePropertyStatusEntryPreflight(propertyID: fixture.property.id)

        XCTAssertTrue(badge.showPendingExport)
        XCTAssertFalse(badge.showLock)
        XCTAssertEqual(entry?.decision, "allow")
        XCTAssertEqual(entry?.reason, "pending_export_owned_by_current_actor")
        XCTAssertTrue(fixture.appState.isPendingDelivery(session))
        XCTAssertEqual(fixture.appState.latestPendingExportSession(for: fixture.property.id)?.id, session.id)
    }

    func testFreshOwnedPendingExportOpensRecovery() async throws {
        let fixture = try makeCutoverFixture()
        let sessionID = UUID()
        let deviceID = fixture.appState._debugCurrentDeviceIdentifierForTests()
        let owned = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .pendingExport,
            pendingExportSessionID: sessionID,
            ownerUserID: nil,
            ownerDeviceID: deviceID,
            updatedBy: fixture.userID
        )
        fixture.appState._debugSetPropertyStatusFetchOverrideForTests { _, _ in [owned] }
        fixture.appState._debugSetLightweightPropertyEntryStatusOverrideForTests { propertyID, _, _ in
            AppState.LightweightPropertyEntryStatus(
                entryState: .pendingExport,
                propertyID: propertyID,
                lockSessionID: sessionID,
                lockedByUserID: nil,
                lockedByEmail: nil,
                lockedByDeviceID: deviceID,
                lockedAt: Date(),
                updatedAt: Date(),
                serverTimestamp: Date(),
                lockAgeSeconds: 0,
                requiresFallback: false,
                reason: "pending_export_blocks_entry"
            )
        }

        let allowed = await fixture.appState.evaluateFreshPropertyTapEntryPreflight(
            propertyID: fixture.property.id,
            context: "test_owned_pending_export"
        )
        XCTAssertEqual(allowed?.reason, "pending_export_owned_by_current_actor")
        XCTAssertNil(allowed?.block)

    }

    func testFreshPendingExportForOtherUserOnSameDeviceStaysLocked() async throws {
        let fixture = try makeCutoverFixture()
        let sessionID = UUID()
        let deviceID = fixture.appState._debugCurrentDeviceIdentifierForTests()
        let otherUser = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .pendingExport,
            pendingExportSessionID: sessionID,
            ownerUserID: UUID(),
            ownerDeviceID: deviceID,
            updatedBy: UUID()
        )
        fixture.appState._debugSetPropertyStatusFetchOverrideForTests { _, _ in [otherUser] }
        fixture.appState._debugSetLightweightPropertyEntryStatusOverrideForTests { propertyID, _, _ in
            AppState.LightweightPropertyEntryStatus(
                entryState: .pendingExport,
                propertyID: propertyID,
                lockSessionID: sessionID,
                lockedByUserID: otherUser.ownerUserID,
                lockedByEmail: nil,
                lockedByDeviceID: deviceID,
                lockedAt: Date(),
                updatedAt: Date(),
                serverTimestamp: Date(),
                lockAgeSeconds: 0,
                requiresFallback: false,
                reason: "pending_export_blocks_entry"
            )
        }
        let blocked = await fixture.appState.evaluateFreshPropertyTapEntryPreflight(
            propertyID: fixture.property.id,
            context: "test_other_user_pending_export"
        )
        XCTAssertEqual(blocked?.source, "lightweight_property_entry_status")
        XCTAssertEqual(blocked?.decision, "block")
        XCTAssertEqual(blocked?.block?.blockContext, "pending_export")
    }

    func testSamePendingExportLocksAnotherDeviceEvenForSameUser() throws {
        let fixture = try makeCutoverFixture()
        let session = try seedCapturedPendingExportSession(
            propertyID: fixture.property.id,
            localStore: fixture.localStore
        )
        fixture.appState.refreshPropertySessionState(propertyID: fixture.property.id)
        let record = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .pendingExport,
            pendingExportSessionID: session.id,
            ownerUserID: fixture.userID,
            ownerDeviceID: "device-a-origin"
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([record])

        let badge = fixture.appState.propertyCardBadgeModel(for: fixture.property.id)
        let entry = fixture.appState.evaluatePropertyStatusEntryPreflight(propertyID: fixture.property.id)

        XCTAssertTrue(badge.showPendingExport)
        XCTAssertFalse(badge.showLock)
        XCTAssertEqual(entry?.decision, "block")
        XCTAssertEqual(entry?.reason, "pending_export_owned_by_other_actor")
        XCTAssertEqual(entry?.block?.blockContext, "pending_export")
        XCTAssertFalse(fixture.appState.isPendingDelivery(session))
        XCTAssertNil(fixture.appState.latestPendingExportSession(for: fixture.property.id))
    }

    func testRemotePendingExportLockDetailDisplaysOwnerEmail() async throws {
        let fixture = try makeCutoverFixture()
        await stabilizeAsyncFixtureAuthContext(fixture)
        let ownerID = UUID()
        let pendingSince = Date(timeIntervalSinceReferenceDate: 809_255_700)
        fixture.appState._debugSetActiveOrganizationMembersForTests([
            OrganizationAccessMember(
                id: ownerID,
                email: "owner@example.com",
                fullName: nil,
                role: "field",
                accessScope: "org"
            )
        ])
        let record = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .pendingExport,
            pendingExportSessionID: UUID(),
            ownerUserID: ownerID,
            ownerDeviceID: "device-a-origin",
            updatedAt: pendingSince
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([record])

        let evaluation = await fixture.appState.evaluateFreshPropertyStatusEntryPreflight(
            propertyID: fixture.property.id,
            context: "test_pending_export_owner_email"
        )
        let block = try XCTUnwrap(evaluation.decision?.block)
        let message = AppState.sessionEntryBlockMessage(for: block) { _ in "Aug 19, 9:15 AM" }

        XCTAssertEqual(block.blockContext, "pending_export")
        XCTAssertEqual(block.ownerDescription, "owner@example.com")
        XCTAssertEqual(message, "Locked by: owner@example.com")
    }

    func testRemotePendingExportLockDetailUsesUpdatedByOwnerEmailWhenOwnerFieldsAreCleared() async throws {
        let fixture = try makeCutoverFixture()
        await stabilizeAsyncFixtureAuthContext(fixture)
        let ownerID = UUID()
        let pendingSince = Date(timeIntervalSinceReferenceDate: 809_255_700)
        fixture.appState._debugSetActiveOrganizationMembersForTests([
            OrganizationAccessMember(
                id: ownerID,
                email: "device-a@example.com",
                fullName: nil,
                role: "field",
                accessScope: "org"
            )
        ])
        let record = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .pendingExport,
            pendingExportSessionID: UUID(),
            ownerUserID: nil,
            ownerDeviceID: nil,
            updatedAt: pendingSince,
            updatedBy: ownerID
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([record])

        let evaluation = await fixture.appState.evaluateFreshPropertyStatusEntryPreflight(
            propertyID: fixture.property.id,
            context: "test_pending_export_updated_by_owner_email"
        )
        let block = try XCTUnwrap(evaluation.decision?.block)
        let message = AppState.sessionEntryBlockMessage(for: block) { _ in "Aug 19, 9:15 AM" }

        XCTAssertEqual(block.ownerDescription, "device-a@example.com")
        XCTAssertEqual(message, "Locked by: device-a@example.com")
    }

    func testRemotePendingExportLockDetailFallsBackWhenOwnerEmailMissing() async throws {
        let fixture = try makeCutoverFixture()
        await stabilizeAsyncFixtureAuthContext(fixture)
        let ownerID = UUID()
        let record = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .pendingExport,
            pendingExportSessionID: UUID(),
            ownerUserID: ownerID,
            ownerDeviceID: "device-a-origin"
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([record])

        let evaluation = await fixture.appState.evaluateFreshPropertyStatusEntryPreflight(
            propertyID: fixture.property.id,
            context: "test_pending_export_owner_missing"
        )
        let block = try XCTUnwrap(evaluation.decision?.block)
        let message = AppState.sessionEntryBlockMessage(for: block) { _ in "Aug 19, 9:15 AM" }

        XCTAssertEqual(block.ownerDescription, "another user")
        XCTAssertFalse(message.contains(ownerID.uuidString))
        XCTAssertFalse(message.contains("device-a-origin"))
        XCTAssertEqual(message, "Locked by: another user")
    }

    func testPendingExportWithClearedOwnerFieldsRemainsAccessibleOnOriginatingDevicePackage() throws {
        let fixture = try makeCutoverFixture()
        let session = try seedCapturedPendingExportSession(
            propertyID: fixture.property.id,
            localStore: fixture.localStore
        )
        let currentDeviceID = fixture.appState._debugCurrentDeviceIdentifierForTests()
        _ = try fixture.localStore.createSessionArchiveSnapshot(
            session: session,
            trigger: "test_pending_export_origin",
            deviceID: currentDeviceID
        )
        fixture.appState.refreshPropertySessionState(propertyID: fixture.property.id)
        let record = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .pendingExport,
            pendingExportSessionID: session.id,
            ownerUserID: nil,
            ownerDeviceID: nil,
            updatedBy: fixture.userID
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([record])

        let badge = fixture.appState.propertyCardBadgeModel(for: fixture.property.id)
        let entry = fixture.appState.evaluatePropertyStatusEntryPreflight(propertyID: fixture.property.id)

        XCTAssertTrue(badge.showPendingExport)
        XCTAssertFalse(badge.showLock)
        XCTAssertEqual(entry?.decision, "allow")
        XCTAssertEqual(entry?.reason, "pending_export_owned_by_current_actor")
        XCTAssertTrue(fixture.appState.isPendingDelivery(session))
        XCTAssertEqual(fixture.appState.latestPendingExportSession(for: fixture.property.id)?.id, session.id)
    }

    func testPendingExportWithClearedOwnerFieldsStillLocksAnotherDeviceWithoutOriginPackage() throws {
        let fixture = try makeCutoverFixture()
        let session = try seedCapturedPendingExportSession(
            propertyID: fixture.property.id,
            localStore: fixture.localStore
        )
        fixture.appState.refreshPropertySessionState(propertyID: fixture.property.id)
        let record = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .pendingExport,
            pendingExportSessionID: session.id,
            ownerUserID: nil,
            ownerDeviceID: nil,
            updatedBy: fixture.userID
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([record])

        let badge = fixture.appState.propertyCardBadgeModel(for: fixture.property.id)
        let entry = fixture.appState.evaluatePropertyStatusEntryPreflight(propertyID: fixture.property.id)

        XCTAssertTrue(badge.showPendingExport)
        XCTAssertFalse(badge.showLock)
        XCTAssertEqual(entry?.decision, "block")
        XCTAssertEqual(entry?.reason, "pending_export_owned_by_other_actor")
        XCTAssertFalse(fixture.appState.isPendingDelivery(session))
        XCTAssertNil(fixture.appState.latestPendingExportSession(for: fixture.property.id))
    }

    func testClaimRecoveryLoadsExistingPendingExportInsteadOfCreatingCaptureSession() throws {
        let fixture = try makeCutoverFixture()
        let session = try seedCapturedPendingExportSession(
            propertyID: fixture.property.id,
            localStore: fixture.localStore
        )
        let currentDeviceID = fixture.appState._debugCurrentDeviceIdentifierForTests()
        _ = try fixture.localStore.createSessionArchiveSnapshot(
            session: session,
            trigger: "test_claim_pending_export",
            deviceID: currentDeviceID
        )
        fixture.appState.refreshPropertySessionState(propertyID: fixture.property.id)
        let record = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .pendingExport,
            pendingExportSessionID: session.id,
            ownerUserID: nil,
            ownerDeviceID: nil,
            updatedBy: fixture.userID
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([record])

        let recovery = fixture.appState.recoverLocalPendingExportForPropertyOpen(propertyID: fixture.property.id)

        XCTAssertEqual(recovery?.session.id, session.id)
        XCTAssertEqual(fixture.appState.currentSession?.id, session.id)
        XCTAssertEqual(fixture.appState.currentSession?.status, .completed)
        XCTAssertTrue(fixture.appState.currentSession?.isSealed == true)
        XCTAssertNil(fixture.appState.currentSession?.firstDeliveredAt)
    }

    func testClaimRecoveryDoesNotUnlockRemotePendingExportWithoutOriginPackage() throws {
        let fixture = try makeCutoverFixture()
        let session = try seedCapturedPendingExportSession(
            propertyID: fixture.property.id,
            localStore: fixture.localStore
        )
        fixture.appState.refreshPropertySessionState(propertyID: fixture.property.id)
        let record = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .pendingExport,
            pendingExportSessionID: session.id,
            ownerUserID: nil,
            ownerDeviceID: nil,
            updatedBy: fixture.userID
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([record])

        XCTAssertNil(fixture.appState.recoverLocalPendingExportForPropertyOpen(propertyID: fixture.property.id))
        XCTAssertNil(fixture.appState.currentSession)
    }

    func testFreshOccupiedPropertyStatusShowsLockedBadgeForNonOwner() throws {
        let fixture = try makeCutoverFixture()
        let record = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .occupied,
            activeSessionID: UUID(),
            ownerUserID: UUID(),
            ownerDeviceID: "other-device",
            heartbeatAt: Date()
        )

        fixture.appState._debugReplacePropertyStatusCacheForTests([record])

        let badge = fixture.appState.propertyCardBadgeModel(for: fixture.property.id)
        XCTAssertEqual(badge.badgeSource, "property_status")
        XCTAssertTrue(badge.showLock)
        XCTAssertFalse(badge.showDraft)
        XCTAssertFalse(badge.showPendingExport)
    }

    func testStaleOccupiedPropertyStatusHidesExpiredLockBadge() throws {
        let fixture = try makeCutoverFixture()
        let record = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .occupied,
            activeSessionID: UUID(),
            ownerUserID: UUID(),
            ownerDeviceID: "other-device",
            heartbeatAt: Date().addingTimeInterval(-4 * 60),
            updatedAt: Date().addingTimeInterval(-4 * 60)
        )

        fixture.appState.locallyLockedPropertyIDs.insert(fixture.property.id)
        fixture.appState._debugReplacePropertyStatusCacheForTests([record])

        let badge = fixture.appState.propertyCardBadgeModel(for: fixture.property.id)
        XCTAssertEqual(badge.badgeSource, "property_status")
        XCTAssertFalse(badge.showLock)
        XCTAssertFalse(badge.showDraft)
        XCTAssertFalse(badge.showPendingExport)
    }

    func testOldDraftPropertyStatusStillShowsLockedBadgeForNonOwner() throws {
        let fixture = try makeCutoverFixture()
        let record = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .draft,
            draftSessionID: UUID(),
            ownerUserID: UUID(),
            ownerDeviceID: "other-device",
            heartbeatAt: Date().addingTimeInterval(-4 * 60)
        )

        fixture.appState._debugReplacePropertyStatusCacheForTests([record])

        let badge = fixture.appState.propertyCardBadgeModel(for: fixture.property.id)
        XCTAssertEqual(badge.badgeSource, "property_status")
        XCTAssertTrue(badge.showLock)
        XCTAssertFalse(badge.showDraft)
        XCTAssertFalse(badge.showPendingExport)
    }

    func testOldPendingExportPropertyStatusStillShowsPendingExportBadge() throws {
        let fixture = try makeCutoverFixture()
        let record = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .pendingExport,
            pendingExportSessionID: UUID(),
            ownerUserID: UUID(),
            ownerDeviceID: "other-device",
            heartbeatAt: Date().addingTimeInterval(-4 * 60)
        )

        fixture.appState._debugReplacePropertyStatusCacheForTests([record])

        let badge = fixture.appState.propertyCardBadgeModel(for: fixture.property.id)
        XCTAssertEqual(badge.badgeSource, "property_status")
        XCTAssertFalse(badge.showLock)
        XCTAssertFalse(badge.showDraft)
        XCTAssertTrue(badge.showPendingExport)
    }

    func testMissingPropertyStatusRowDoesNotReconstructLegacyDraftBadge() throws {
        let fixture = try makeCutoverFixture()
        let draft = try seedCapturedDraft(propertyID: fixture.property.id, localStore: fixture.localStore)
        fixture.appState._debugRefreshPropertiesLocallyForTests()
        fixture.appState._debugSetSessionCoordinationStateForTests(
            sessionID: draft.id,
            lockedByUserID: fixture.userID,
            lockedByDeviceID: fixture.appState._debugCurrentDeviceIdentifierForTests(),
            lockedAt: Date()
        )

        let badge = fixture.appState.propertyCardBadgeModel(for: fixture.property.id)
        XCTAssertEqual(badge.badgeSource, "property_status_missing")
        XCTAssertFalse(badge.showDraft)
        XCTAssertFalse(badge.showLock)
        XCTAssertFalse(badge.showPendingExport)
        XCTAssertEqual(badge.draftReason, "missing_property_status_row")
        XCTAssertEqual(badge.lockReason, "missing_property_status_row")
        XCTAssertEqual(fixture.appState.draftPropertyCount(), 0)
        XCTAssertEqual(fixture.appState.draftCountSource(), "property_status_missing_rows")
    }

    func testPropertyStatusNonOwnerDraftBlocksEntryBeforeSessionCreation() throws {
        let fixture = try makeCutoverFixture()
        let record = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .draft,
            draftSessionID: UUID(),
            ownerUserID: UUID(),
            ownerDeviceID: "other-device"
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([record])

        fixture.appState.selectProperty(id: fixture.property.id)
        let session = fixture.appState.startSession()

        XCTAssertNil(session)
        XCTAssertNil(fixture.appState.currentSession)
        XCTAssertTrue(fixture.appState.sessions(for: fixture.property.id).isEmpty)
    }

    func testPropertyStatusOwnerDraftAllowsEntryAndReusesDraft() throws {
        let fixture = try makeCutoverFixture()
        let draft = try seedCapturedDraft(propertyID: fixture.property.id, localStore: fixture.localStore)
        fixture.appState._debugRefreshPropertiesLocallyForTests()
        let record = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .draft,
            draftSessionID: draft.id,
            ownerUserID: fixture.userID,
            ownerDeviceID: fixture.appState._debugCurrentDeviceIdentifierForTests()
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([record])

        fixture.appState.selectProperty(id: fixture.property.id)
        let session = fixture.appState.startSession()

        XCTAssertEqual(session?.id, draft.id)
        XCTAssertEqual(fixture.appState.currentSession?.id, draft.id)
    }

    func testPropertyStatusNonOwnerOccupiedBlocksEntry() throws {
        let fixture = try makeCutoverFixture()
        let record = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .occupied,
            activeSessionID: UUID(),
            ownerUserID: UUID(),
            ownerDeviceID: "other-device"
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([record])

        fixture.appState.selectProperty(id: fixture.property.id)
        let session = fixture.appState.startSession()

        XCTAssertNil(session)
        XCTAssertNil(fixture.appState.currentSession)
        XCTAssertTrue(fixture.appState.sessions(for: fixture.property.id).isEmpty)
    }

    func testPropertyStatusPendingExportBlocksEntryBeforeNewDraft() throws {
        let fixture = try makeCutoverFixture()
        let record = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .pendingExport,
            pendingExportSessionID: UUID(),
            ownerUserID: UUID(),
            ownerDeviceID: "other-device"
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([record])

        fixture.appState.selectProperty(id: fixture.property.id)
        let session = fixture.appState.startSession()

        XCTAssertNil(session)
        XCTAssertNil(fixture.appState.currentSession)
        XCTAssertTrue(fixture.appState.sessions(for: fixture.property.id).isEmpty)
    }

    func testPropertyStatusExportedAllowsEntry() throws {
        let fixture = try makeCutoverFixture()
        let record = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .exported,
            lastExportedSessionID: UUID(),
            ownerUserID: nil,
            ownerDeviceID: nil
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([record])

        fixture.appState.selectProperty(id: fixture.property.id)
        let session = fixture.appState.startSession()

        XCTAssertNotNil(session)
        XCTAssertEqual(session?.propertyID, fixture.property.id)
        XCTAssertEqual(fixture.appState.currentSession?.id, session?.id)
    }

    func testCachedExportedFreshRemoteOccupiedByOtherBlocksEntry() async throws {
        let fixture = try makeCutoverFixture()
        let cachedExported = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .exported,
            lastExportedSessionID: UUID(),
            ownerUserID: nil,
            ownerDeviceID: nil
        )
        let freshOccupied = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .occupied,
            activeSessionID: UUID(),
            ownerUserID: UUID(),
            ownerDeviceID: "device-b"
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([cachedExported])
        fixture.appState._debugSetPropertyStatusFetchOverrideForTests { _, _ in
            [freshOccupied]
        }

        let evaluation = await fixture.appState._debugEvaluateFreshPropertyStatusEntryPreflightForTests(
            propertyID: fixture.property.id,
            context: "test_cached_exported_fresh_occupied"
        )

        XCTAssertEqual(evaluation.source, "property_status_fresh")
        XCTAssertEqual(evaluation.decision?.decision, "block")
        XCTAssertEqual(evaluation.decision?.reason, "occupied_owned_by_other_actor")
        XCTAssertFalse(evaluation.skipCachedPropertyStatusPreflight)

        fixture.appState.selectProperty(id: fixture.property.id)
        let session = fixture.appState.startSession()
        XCTAssertNil(session)
        XCTAssertNil(fixture.appState.currentSession)
    }

    func testCachedIdleFreshRemoteOccupiedByOtherBlocksEntry() async throws {
        let fixture = try makeCutoverFixture()
        let cachedIdle = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .idle
        )
        let freshOccupied = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .occupied,
            activeSessionID: UUID(),
            ownerUserID: UUID(),
            ownerDeviceID: "device-b"
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([cachedIdle])
        fixture.appState._debugSetPropertyStatusFetchOverrideForTests { _, _ in
            [freshOccupied]
        }

        let evaluation = await fixture.appState._debugEvaluateFreshPropertyStatusEntryPreflightForTests(
            propertyID: fixture.property.id,
            context: "test_cached_idle_fresh_occupied"
        )

        XCTAssertEqual(evaluation.source, "property_status_fresh")
        XCTAssertEqual(evaluation.decision?.decision, "block")
        XCTAssertEqual(evaluation.decision?.reason, "occupied_owned_by_other_actor")

        fixture.appState.selectProperty(id: fixture.property.id)
        XCTAssertNil(fixture.appState.startSession())
    }

    func testStaleOccupiedPropertyStatusAllowsRpcClaimPath() async throws {
        let fixture = try makeCutoverFixture()
        let staleOccupied = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .occupied,
            activeSessionID: UUID(),
            ownerUserID: UUID(),
            ownerDeviceID: "device-b",
            heartbeatAt: Date().addingTimeInterval(-45 * 60),
            updatedAt: Date().addingTimeInterval(-45 * 60)
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([staleOccupied])
        fixture.appState._debugSetPropertyStatusFetchOverrideForTests { _, _ in
            [staleOccupied]
        }

        let evaluation = await fixture.appState._debugEvaluateFreshPropertyStatusEntryPreflightForTests(
            propertyID: fixture.property.id,
            context: "test_stale_occupied_claimable"
        )

        XCTAssertEqual(evaluation.source, "property_status_fresh")
        XCTAssertEqual(evaluation.decision?.decision, "allow")
        XCTAssertEqual(evaluation.decision?.reason, "occupied_stale_claimable_via_rpc")
        XCTAssertNil(evaluation.decision?.block)
    }

    func testStaleOccupiedEntryProbeKeepsPropertyRowAvailable() async throws {
        let fixture = try makeCutoverFixture()
        let sessionID = UUID()
        let ownerID = UUID()
        let staleAt = Date().addingTimeInterval(-45 * 60)
        let staleOccupied = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .occupied,
            activeSessionID: sessionID,
            ownerUserID: ownerID,
            ownerDeviceID: "other-device",
            heartbeatAt: staleAt,
            updatedAt: staleAt
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([staleOccupied])
        XCTAssertFalse(fixture.appState.propertyCardBadgeModel(for: fixture.property.id).showLock)

        fixture.appState._debugSetLightweightPropertyEntryStatusOverrideForTests { propertyID, _, _ in
            AppState.LightweightPropertyEntryStatus(
                entryState: .staleClaimable,
                propertyID: propertyID,
                lockSessionID: sessionID,
                lockedByUserID: ownerID,
                lockedByEmail: "demo@scoutclear.com",
                lockedByDeviceID: "other-device",
                lockedAt: staleAt,
                updatedAt: staleAt,
                serverTimestamp: Date(),
                lockAgeSeconds: 45 * 60,
                requiresFallback: false,
                reason: "stale_occupied"
            )
        }
        await fixture.appState.refreshLightweightPropertyEntryLocks(
            propertyIDs: [fixture.property.id],
            reason: "test_home"
        )
        XCTAssertFalse(fixture.appState.propertyCardBadgeModel(for: fixture.property.id).showLock)

        fixture.appState._debugSetLightweightPropertyEntryStatusOverrideForTests { propertyID, _, _ in
            AppState.LightweightPropertyEntryStatus(
                entryState: .unlockedAndClaimed,
                propertyID: propertyID,
                lockSessionID: nil,
                lockedByUserID: nil,
                lockedByEmail: nil,
                lockedByDeviceID: nil,
                lockedAt: nil,
                updatedAt: Date(),
                serverTimestamp: Date(),
                lockAgeSeconds: nil,
                requiresFallback: false,
                reason: "unlocked"
            )
        }
        await fixture.appState.refreshLightweightPropertyEntryLocks(
            propertyIDs: [fixture.property.id],
            reason: "test_home_refresh"
        )
        XCTAssertFalse(fixture.appState.propertyCardBadgeModel(for: fixture.property.id).showLock)
    }

    func testStaleEntryWaitsForSessionClaimAndBlocksProtectedWork() async throws {
        let fixture = try makeCutoverFixture()
        let sessionID = UUID()
        let staleAt = Date().addingTimeInterval(-45 * 60)
        let record = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .occupied,
            activeSessionID: sessionID,
            ownerUserID: UUID(),
            ownerDeviceID: "other-device",
            heartbeatAt: staleAt,
            updatedAt: staleAt
        )
        fixture.appState._debugSetPropertyStatusFetchOverrideForTests { _, _ in [record] }
        fixture.appState._debugSetLightweightPropertyEntryStatusOverrideForTests { propertyID, targetSessionID, deviceID in
            AppState.LightweightPropertyEntryStatus(
                entryState: targetSessionID == nil ? .staleClaimable : .unlockedAndClaimed,
                propertyID: propertyID,
                lockSessionID: targetSessionID ?? sessionID,
                lockedByUserID: record.ownerUserID,
                lockedByEmail: nil,
                lockedByDeviceID: targetSessionID == nil ? "other-device" : deviceID,
                lockedAt: staleAt,
                updatedAt: staleAt,
                serverTimestamp: Date(),
                lockAgeSeconds: 45 * 60,
                requiresFallback: false,
                reason: targetSessionID == nil ? "occupied_stale_claimable" : "claimed_from_idle"
            )
        }
        fixture.appState._debugSetStalePropertyLockReleaseOverrideForTests { _ in
            XCTFail("The read-only entry probe must not call the separate stale-release RPC")
            return (released: false, message: "unexpected_release")
        }
        let pickerDecision = await fixture.appState.evaluateFreshPropertyTapEntryPreflight(
            propertyID: fixture.property.id,
            context: "test_stale_picker"
        )
        XCTAssertNil(pickerDecision?.block)
        let claimed = await fixture.appState.runFastRuntimePrototype(
            propertyID: fixture.property.id,
            sessionType: .fullDocumentation,
            prepareTempStorage: false,
            releaseClaim: false
        )
        XCTAssertEqual(claimed.entryState, .unlockedAndClaimed)
        XCTAssertNotNil(claimed.context)

        fixture.appState._debugSetLightweightPropertyEntryStatusOverrideForTests { propertyID, _, _ in
            AppState.LightweightPropertyEntryStatus(
                entryState: .staleClaimable,
                propertyID: propertyID,
                lockSessionID: sessionID,
                lockedByUserID: record.ownerUserID,
                lockedByEmail: nil,
                lockedByDeviceID: "other-device",
                lockedAt: staleAt,
                updatedAt: staleAt,
                serverTimestamp: Date(),
                lockAgeSeconds: 45 * 60,
                requiresFallback: false,
                reason: "occupied_stale_claimable"
            )
        }
        let protectedPickerDecision = await fixture.appState.evaluateFreshPropertyTapEntryPreflight(
            propertyID: fixture.property.id,
            context: "test_protected_picker"
        )
        XCTAssertNil(protectedPickerDecision?.block)
        let protectedClaim = await fixture.appState.runFastRuntimePrototype(
            propertyID: fixture.property.id,
            sessionType: .fullDocumentation,
            prepareTempStorage: false,
            releaseClaim: false
        )
        XCTAssertEqual(protectedClaim.entryState, .staleClaimable)
        XCTAssertNil(protectedClaim.context)
        XCTAssertEqual(protectedClaim.entryBlock?.blockContext, "occupied")
    }

    func testExpiredOccupiedLeaseStopsShowingLockedForAllMembers() {
        let ownerID = UUID()
        let record = makeStatusRecord(
            propertyID: UUID(), orgID: UUID(), status: .occupied,
            activeSessionID: UUID(), ownerUserID: ownerID,
            ownerDeviceID: "other-device", heartbeatAt: Date().addingTimeInterval(-4 * 60),
            updatedAt: Date().addingTimeInterval(-4 * 60)
        )
        let ownerView = AppState.makePropertyStatusCompareAnswer(
            record: record, currentUserID: ownerID, currentDeviceID: "this-device"
        )
        let otherView = AppState.makePropertyStatusCompareAnswer(
            record: record, currentUserID: UUID(), currentDeviceID: "this-device"
        )
        XCTAssertEqual(ownerView.visibleBadgeState, .idle)
        XCTAssertEqual(otherView.visibleBadgeState, .idle)
    }

    func testRecentStatusWriteKeepsOldHeartbeatLocked() {
        let record = makeStatusRecord(
            propertyID: UUID(), orgID: UUID(), status: .occupied,
            activeSessionID: UUID(), ownerUserID: UUID(),
            ownerDeviceID: "other-device", heartbeatAt: Date().addingTimeInterval(-4 * 60),
            updatedAt: Date().addingTimeInterval(-60)
        )
        let view = AppState.makePropertyStatusCompareAnswer(
            record: record, currentUserID: UUID(), currentDeviceID: "this-device"
        )
        XCTAssertEqual(view.visibleBadgeState, .locked)
    }

    func testDraftPropertyStatusDoesNotAutoExpireFromOldHeartbeat() async throws {
        let fixture = try makeCutoverFixture()
        let staleDraft = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .draft,
            activeSessionID: UUID(),
            draftSessionID: UUID(),
            ownerUserID: UUID(),
            ownerDeviceID: "device-b",
            heartbeatAt: Date().addingTimeInterval(-45 * 60)
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([staleDraft])

        let evaluation = await fixture.appState._debugEvaluateFreshPropertyStatusEntryPreflightForTests(
            propertyID: fixture.property.id,
            context: "test_stale_draft_still_blocks"
        )

        XCTAssertEqual(evaluation.source, "property_status_cached")
        XCTAssertEqual(evaluation.decision?.decision, "block")
        XCTAssertEqual(evaluation.decision?.reason, "draft_owned_by_other_actor")
        XCTAssertEqual(evaluation.decision?.block?.blockContext, "draft")
    }

    func testPendingExportPropertyStatusDoesNotAutoExpireFromOldHeartbeat() async throws {
        let fixture = try makeCutoverFixture()
        let stalePendingExport = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .pendingExport,
            pendingExportSessionID: UUID(),
            heartbeatAt: Date().addingTimeInterval(-45 * 60)
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([stalePendingExport])

        let evaluation = await fixture.appState._debugEvaluateFreshPropertyStatusEntryPreflightForTests(
            propertyID: fixture.property.id,
            context: "test_stale_pending_export_still_blocks"
        )

        XCTAssertEqual(evaluation.source, "property_status_cached")
        XCTAssertEqual(evaluation.decision?.decision, "block")
        XCTAssertEqual(evaluation.decision?.reason, "pending_export_owned_by_other_actor")
        XCTAssertEqual(evaluation.decision?.block?.blockContext, "pending_export")
    }

    func testCachedOccupiedFreshRemoteIdleAllowsEntryAfterZeroPhotoRelease() async throws {
        let fixture = try makeCutoverFixture()
        let cachedOccupied = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .occupied,
            activeSessionID: UUID(),
            ownerUserID: UUID(),
            ownerDeviceID: "device-b"
        )
        let freshIdle = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .idle
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([cachedOccupied])
        fixture.appState._debugSetPropertyStatusFetchOverrideForTests { _, _ in
            [freshIdle]
        }

        let evaluation = await fixture.appState._debugEvaluateFreshPropertyStatusEntryPreflightForTests(
            propertyID: fixture.property.id,
            context: "test_cached_occupied_fresh_idle"
        )

        XCTAssertEqual(evaluation.source, "property_status_fresh")
        XCTAssertEqual(evaluation.decision?.decision, "allow")
        XCTAssertEqual(evaluation.decision?.reason, "status_idle")
        XCTAssertEqual(fixture.appState.propertyStatusRecord(for: fixture.property.id)?.status, .idle)

        fixture.appState.selectProperty(id: fixture.property.id)
        let session = fixture.appState.startSession()
        XCTAssertNotNil(session)
        XCTAssertEqual(session?.propertyID, fixture.property.id)
    }

    func testRemotePropertyStatusReadFailureBlocksCanonicalEntryPath() async throws {
        let fixture = try makeCutoverFixture()
        let cachedExported = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .exported,
            lastExportedSessionID: UUID(),
            ownerUserID: nil,
            ownerDeviceID: nil
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([cachedExported])
        fixture.appState._debugSetPropertyStatusFetchOverrideForTests { _, _ in
            throw NSError(
                domain: "PropertyStatusFreshReadTest",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "forced fresh read failure"]
            )
        }

        let evaluation = await fixture.appState._debugEvaluateFreshPropertyStatusEntryPreflightForTests(
            propertyID: fixture.property.id,
            context: "test_fresh_read_failure"
        )

        XCTAssertEqual(evaluation.decision?.decision, "block")
        XCTAssertEqual(evaluation.decision?.block?.blockContext, "missing_property_status")
        XCTAssertFalse(evaluation.skipCachedPropertyStatusPreflight)
        XCTAssertEqual(evaluation.source, "property_status_unverified")
        XCTAssertEqual(evaluation.reason, "fresh_read_failed")

        fixture.appState.selectProperty(id: fixture.property.id)
        let session = fixture.appState.startSession(
            skipPropertyStatusPreflight: evaluation.skipCachedPropertyStatusPreflight
        )
        XCTAssertNil(session)
        XCTAssertNil(fixture.appState.currentSession)
    }

    func testMissingPropertyStatusFreshPreflightBlocksUntilCanonicalRowExists() async throws {
        let fixture = try makeCutoverFixture()

        let evaluation = await fixture.appState._debugEvaluateFreshPropertyStatusEntryPreflightForTests(
            propertyID: fixture.property.id,
            context: "test_missing_row"
        )

        XCTAssertEqual(evaluation.decision?.decision, "block")
        XCTAssertEqual(evaluation.decision?.block?.blockContext, "missing_property_status")
        XCTAssertFalse(evaluation.skipCachedPropertyStatusPreflight)
        XCTAssertEqual(evaluation.source, "property_status_missing")
        XCTAssertEqual(evaluation.reason, "fresh_read_missing_row")

        fixture.appState.selectProperty(id: fixture.property.id)
        let session = fixture.appState.startSession()
        XCTAssertNil(session)
        XCTAssertNil(fixture.appState.currentSession)
    }

    func testMissingPropertyStatusEntryBlocksLegacyStartSession() throws {
        let fixture = try makeCutoverFixture()

        fixture.appState.selectProperty(id: fixture.property.id)
        let session = fixture.appState.startSession()

        XCTAssertNil(session)
        XCTAssertNil(fixture.appState.currentSession)
    }

    func testLoadDraftSessionBlockedByNonOwnerPropertyStatus() throws {
        let fixture = try makeCutoverFixture()
        _ = try seedCapturedDraft(propertyID: fixture.property.id, localStore: fixture.localStore)
        fixture.appState._debugRefreshPropertiesLocallyForTests()
        let record = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .draft,
            draftSessionID: UUID(),
            ownerUserID: UUID(),
            ownerDeviceID: "other-device"
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([record])

        let loaded = fixture.appState.loadDraftSession(for: fixture.property.id)

        XCTAssertNil(loaded)
        XCTAssertNil(fixture.appState.currentSession)
    }

    func testCurrentOwnerMaterialDraftCanFastPresentFromCachedStatus() throws {
        let fixture = try makeCutoverFixture()
        let draft = try seedCapturedDraft(propertyID: fixture.property.id, localStore: fixture.localStore)
        fixture.appState._debugRefreshPropertiesLocallyForTests()
        fixture.appState.selectProperty(id: fixture.property.id)
        fixture.appState.currentSession = draft
        let record = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .draft,
            activeSessionID: draft.id,
            draftSessionID: draft.id,
            ownerUserID: fixture.userID,
            ownerDeviceID: fixture.appState._debugCurrentDeviceIdentifierForTests()
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([record])

        XCTAssertTrue(
            fixture.appState.canFastPresentCurrentMaterialDraftResume(
                propertyID: fixture.property.id
            )
        )
    }

    func testOtherOwnerMaterialDraftCannotFastPresentFromCachedStatus() throws {
        let fixture = try makeCutoverFixture()
        let draft = try seedCapturedDraft(propertyID: fixture.property.id, localStore: fixture.localStore)
        fixture.appState._debugRefreshPropertiesLocallyForTests()
        fixture.appState.selectProperty(id: fixture.property.id)
        fixture.appState.currentSession = draft
        let record = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .draft,
            activeSessionID: draft.id,
            draftSessionID: draft.id,
            ownerUserID: UUID(),
            ownerDeviceID: "other-device"
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([record])

        XCTAssertFalse(
            fixture.appState.canFastPresentCurrentMaterialDraftResume(
                propertyID: fixture.property.id
            )
        )
    }

    func testNoPhotoDraftCannotFastPresentFromCachedStatus() throws {
        let fixture = try makeCutoverFixture()
        fixture.appState.selectProperty(id: fixture.property.id)
        let session = try XCTUnwrap(
            fixture.appState.startSession(skipPropertyStatusPreflight: true)
        )
        let record = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .draft,
            activeSessionID: session.id,
            draftSessionID: session.id,
            ownerUserID: fixture.userID,
            ownerDeviceID: fixture.appState._debugCurrentDeviceIdentifierForTests()
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([record])

        XCTAssertFalse(
            fixture.appState.canFastPresentCurrentMaterialDraftResume(
                propertyID: fixture.property.id
            )
        )
        XCTAssertTrue(
            fixture.appState.currentSessionRequiresInitialSessionTypeSelection(
                propertyID: fixture.property.id
            )
        )
    }

    func testDraftPromotionLocalCacheUpdateShowsOwnerDraftBadgeImmediately() throws {
        let fixture = try makeCutoverFixture()
        let draft = try seedCapturedDraft(propertyID: fixture.property.id, localStore: fixture.localStore)
        fixture.appState._debugRefreshPropertiesLocallyForTests()
        let sessionID = draft.id
        let record = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .draft,
            draftSessionID: sessionID,
            ownerUserID: fixture.userID,
            ownerDeviceID: fixture.appState._debugCurrentDeviceIdentifierForTests()
        )

        fixture.appState._debugUpdateLocalPropertyStatusCacheAfterDraftPromotionForTests(
            record,
            propertyID: fixture.property.id,
            sessionID: sessionID,
            reason: "test_draft_promotion_cache_update"
        )

        let badge = fixture.appState.propertyCardBadgeModel(for: fixture.property.id)
        XCTAssertEqual(fixture.appState.propertyStatusRecord(for: fixture.property.id)?.status, .draft)
        XCTAssertTrue(badge.showDraft)
        XCTAssertFalse(badge.showLock)
        XCTAssertFalse(badge.showPendingExport)
        XCTAssertEqual(fixture.appState.draftPropertyCount(), 1)
    }

    func testDraftPromotionLocalCacheUpdateAcceptsSameUserNullDeviceDraft() throws {
        let fixture = try makeCutoverFixture()
        let draft = try seedCapturedDraft(propertyID: fixture.property.id, localStore: fixture.localStore)
        fixture.appState._debugRefreshPropertiesLocallyForTests()
        let sessionID = draft.id
        let record = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .draft,
            draftSessionID: sessionID,
            ownerUserID: fixture.userID,
            ownerDeviceID: nil
        )

        fixture.appState._debugUpdateLocalPropertyStatusCacheAfterDraftPromotionForTests(
            record,
            propertyID: fixture.property.id,
            sessionID: sessionID,
            reason: "test_same_user_null_device_draft_cache_update"
        )

        let cached = fixture.appState.propertyStatusRecord(for: fixture.property.id)
        let badge = fixture.appState.propertyCardBadgeModel(for: fixture.property.id)
        XCTAssertEqual(cached?.status, .draft)
        XCTAssertEqual(cached?.draftSessionID, sessionID)
        XCTAssertEqual(cached?.ownerUserID, fixture.userID)
        XCTAssertNil(cached?.ownerDeviceID)
        XCTAssertTrue(badge.showDraft)
        XCTAssertFalse(badge.showLock)
        XCTAssertEqual(fixture.appState.draftPropertyCount(), 1)
    }

    func testDraftPromotionLocalCacheUpdateRejectsSameUserDifferentDeviceDraft() throws {
        let fixture = try makeCutoverFixture()
        let draft = try seedCapturedDraft(propertyID: fixture.property.id, localStore: fixture.localStore)
        fixture.appState._debugRefreshPropertiesLocallyForTests()
        let sessionID = draft.id
        let record = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .draft,
            draftSessionID: sessionID,
            ownerUserID: fixture.userID,
            ownerDeviceID: "old-device"
        )

        fixture.appState._debugUpdateLocalPropertyStatusCacheAfterDraftPromotionForTests(
            record,
            propertyID: fixture.property.id,
            sessionID: sessionID,
            reason: "test_same_user_different_device_draft_cache_update"
        )

        let cached = fixture.appState.propertyStatusRecord(for: fixture.property.id)
        let badge = fixture.appState.propertyCardBadgeModel(for: fixture.property.id)
        XCTAssertNil(cached)
        XCTAssertFalse(badge.showDraft)
        XCTAssertFalse(badge.showLock)
        XCTAssertEqual(fixture.appState.draftPropertyCount(), 0)
    }

    func testClaimReturnedOccupiedUpdatesLocalPropertyStatusCache() throws {
        let fixture = try makeCutoverFixture()
        fixture.appState.selectProperty(id: fixture.property.id)
        let session = try XCTUnwrap(fixture.appState.startSession(skipPropertyStatusPreflight: true))
        let record = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .occupied,
            activeSessionID: session.id,
            ownerUserID: fixture.userID,
            ownerDeviceID: fixture.appState._debugCurrentDeviceIdentifierForTests()
        )

        fixture.appState._debugUpdateLocalPropertyStatusCacheAfterClaimForTests(
            record,
            propertyID: fixture.property.id,
            sessionID: session.id,
            reason: "test_claim_cache_update"
        )

        let cached = fixture.appState.propertyStatusRecord(for: fixture.property.id)
        let badge = fixture.appState.propertyCardBadgeModel(for: fixture.property.id)
        XCTAssertEqual(cached?.status, .occupied)
        XCTAssertEqual(cached?.activeSessionID, session.id)
        XCTAssertEqual(cached?.ownerUserID, fixture.userID)
        XCTAssertFalse(badge.showLock)
        XCTAssertFalse(badge.showDraft)
        XCTAssertFalse(badge.showPendingExport)
    }

    func testReleaseReturnedDraftWithSameUserNullDevicePreservesLocalDraftCache() throws {
        let fixture = try makeCutoverFixture()
        let session = try seedCapturedDraft(propertyID: fixture.property.id, localStore: fixture.localStore)
        fixture.appState._debugRefreshPropertiesLocallyForTests()
        let occupiedRecord = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .occupied,
            activeSessionID: session.id,
            ownerUserID: fixture.userID,
            ownerDeviceID: fixture.appState._debugCurrentDeviceIdentifierForTests()
        )
        let draftRecord = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .draft,
            activeSessionID: session.id,
            draftSessionID: session.id,
            ownerUserID: fixture.userID,
            ownerDeviceID: nil
        )
        fixture.appState._debugUpdateLocalPropertyStatusCacheAfterClaimForTests(
            occupiedRecord,
            propertyID: fixture.property.id,
            sessionID: session.id,
            reason: "test_claim_before_draft_preserving_release"
        )

        fixture.appState._debugUpdateLocalPropertyStatusCacheAfterReleaseForTests(
            draftRecord,
            propertyID: fixture.property.id,
            reason: "test_release_returned_draft"
        )

        let cached = fixture.appState.propertyStatusRecord(for: fixture.property.id)
        let badge = fixture.appState.propertyCardBadgeModel(for: fixture.property.id)
        XCTAssertEqual(cached?.status, .draft)
        XCTAssertEqual(cached?.draftSessionID, session.id)
        XCTAssertEqual(cached?.ownerUserID, fixture.userID)
        XCTAssertNil(cached?.ownerDeviceID)
        XCTAssertTrue(badge.showDraft)
        XCTAssertFalse(badge.showLock)
        XCTAssertEqual(fixture.appState.draftPropertyCount(), 1)
    }

    func testReleaseReturnedDraftForNoPhotoSessionIsTreatedAsIdle() throws {
        let fixture = try makeCutoverFixture()
        fixture.appState.selectProperty(id: fixture.property.id)
        let session = try XCTUnwrap(fixture.appState.startSession(skipPropertyStatusPreflight: true))
        let occupiedRecord = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .occupied,
            activeSessionID: session.id,
            ownerUserID: fixture.userID,
            ownerDeviceID: fixture.appState._debugCurrentDeviceIdentifierForTests()
        )
        let noOpDraftRecord = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .draft,
            activeSessionID: session.id,
            draftSessionID: session.id,
            ownerUserID: fixture.userID,
            ownerDeviceID: nil
        )
        fixture.appState._debugUpdateLocalPropertyStatusCacheAfterClaimForTests(
            occupiedRecord,
            propertyID: fixture.property.id,
            sessionID: session.id,
            reason: "test_claim_before_no_photo_release"
        )

        fixture.appState._debugUpdateLocalPropertyStatusCacheAfterReleaseForTests(
            noOpDraftRecord,
            propertyID: fixture.property.id,
            reason: "test_no_photo_release_returned_draft"
        )

        let cached = fixture.appState.propertyStatusRecord(for: fixture.property.id)
        let badge = fixture.appState.propertyCardBadgeModel(for: fixture.property.id)
        XCTAssertEqual(cached?.status, .idle)
        XCTAssertNil(cached?.activeSessionID)
        XCTAssertNil(cached?.draftSessionID)
        XCTAssertFalse(badge.showDraft)
        XCTAssertFalse(badge.showLock)
        XCTAssertFalse(badge.showPendingExport)
        XCTAssertEqual(fixture.appState.draftPropertyCount(), 0)
    }

    func testNoZIPNoOpReleaseRetainsRemoteDraftWithoutShowingLocalDraftBadge() throws {
        let fixture = try makeCutoverFixture()
        let completedSession = try seedCapturedPendingExportSession(
            propertyID: fixture.property.id,
            localStore: fixture.localStore
        )
        _ = try fixture.localStore.createSessionArchiveSnapshot(
            session: completedSession,
            trigger: "completeCurrentSessionWithoutZIP",
            deviceID: fixture.appState._debugCurrentDeviceIdentifierForTests()
        )
        fixture.appState.refreshPropertySessionState(propertyID: fixture.property.id)
        let remoteOnlyDraftSessionID = UUID()
        let returnedDraftRecord = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .draft,
            activeSessionID: remoteOnlyDraftSessionID,
            draftSessionID: remoteOnlyDraftSessionID,
            ownerUserID: fixture.userID,
            ownerDeviceID: fixture.appState._debugCurrentDeviceIdentifierForTests(),
            statusReason: "zero_photo_or_occupancy_release:material_draft_preserved"
        )

        fixture.appState._debugUpdateLocalPropertyStatusCacheAfterReleaseForTests(
            returnedDraftRecord,
            propertyID: fixture.property.id,
            reason: "test_no_zip_no_op_release"
        )

        let cached = fixture.appState.propertyStatusRecord(for: fixture.property.id)
        let badge = fixture.appState.propertyCardBadgeModel(for: fixture.property.id)
        let entry = fixture.appState.evaluatePropertyStatusEntryPreflight(propertyID: fixture.property.id)
        XCTAssertEqual(cached?.status, .draft)
        XCTAssertEqual(cached?.activeSessionID, remoteOnlyDraftSessionID)
        XCTAssertEqual(cached?.draftSessionID, remoteOnlyDraftSessionID)
        XCTAssertFalse(badge.showDraft)
        XCTAssertFalse(badge.showLock)
        XCTAssertFalse(badge.showPendingExport)
        XCTAssertEqual(entry?.decision, "allow")
        XCTAssertEqual(fixture.appState.draftPropertyCount(), 0)
    }

    func testNoZIPStaleZeroPhotoReleaseDraftStatusDoesNotShowDraftBadge() throws {
        let fixture = try makeCutoverFixture()
        let completedSession = try seedCapturedPendingExportSession(
            propertyID: fixture.property.id,
            localStore: fixture.localStore
        )
        _ = try fixture.localStore.createSessionArchiveSnapshot(
            session: completedSession,
            trigger: "completeCurrentSessionWithoutZIP",
            deviceID: fixture.appState._debugCurrentDeviceIdentifierForTests()
        )
        fixture.appState.refreshPropertySessionState(propertyID: fixture.property.id)
        let remoteOnlyDraftSessionID = UUID()
        let staleDraftRecord = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .draft,
            activeSessionID: remoteOnlyDraftSessionID,
            draftSessionID: remoteOnlyDraftSessionID,
            ownerUserID: UUID(),
            ownerDeviceID: "other-device",
            statusReason: "zero_photo_or_occupancy_release:material_draft_preserved"
        )

        fixture.appState._debugReplacePropertyStatusCacheForTests([staleDraftRecord])

        let badge = fixture.appState.propertyCardBadgeModel(for: fixture.property.id)
        let entry = fixture.appState.evaluatePropertyStatusEntryPreflight(propertyID: fixture.property.id)
        XCTAssertFalse(badge.showDraft)
        XCTAssertTrue(badge.showLock)
        XCTAssertFalse(badge.showPendingExport)
        XCTAssertEqual(entry?.decision, "block")
        XCTAssertEqual(entry?.reason, "draft_owned_by_other_actor")
        XCTAssertEqual(fixture.appState.draftPropertyCount(), 0)
    }

    func testZeroPhotoReleaseUpdatesLocalPropertyStatusCacheToIdle() throws {
        let fixture = try makeCutoverFixture()
        fixture.appState.selectProperty(id: fixture.property.id)
        let session = try XCTUnwrap(fixture.appState.startSession(skipPropertyStatusPreflight: true))
        let occupiedRecord = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .occupied,
            activeSessionID: session.id,
            ownerUserID: fixture.userID,
            ownerDeviceID: fixture.appState._debugCurrentDeviceIdentifierForTests()
        )
        let idleRecord = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .idle
        )
        fixture.appState._debugUpdateLocalPropertyStatusCacheAfterClaimForTests(
            occupiedRecord,
            propertyID: fixture.property.id,
            sessionID: session.id,
            reason: "test_claim_before_release"
        )

        fixture.appState._debugUpdateLocalPropertyStatusCacheAfterReleaseForTests(
            idleRecord,
            propertyID: fixture.property.id,
            reason: "test_zero_photo_release"
        )

        let cached = fixture.appState.propertyStatusRecord(for: fixture.property.id)
        let badge = fixture.appState.propertyCardBadgeModel(for: fixture.property.id)
        XCTAssertEqual(cached?.status, .idle)
        XCTAssertNil(cached?.activeSessionID)
        XCTAssertFalse(badge.showLock)
        XCTAssertFalse(badge.showDraft)
        XCTAssertFalse(badge.showPendingExport)
    }

    func testDraftPromotionLocalCacheUpdateRejectsNonOwnerReturnedRow() throws {
        let fixture = try makeCutoverFixture()
        let sessionID = UUID()
        let record = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .draft,
            draftSessionID: sessionID,
            ownerUserID: UUID(),
            ownerDeviceID: "other-device"
        )

        fixture.appState._debugUpdateLocalPropertyStatusCacheAfterDraftPromotionForTests(
            record,
            propertyID: fixture.property.id,
            sessionID: sessionID,
            reason: "test_reject_non_owner_draft_cache_update"
        )

        XCTAssertNil(fixture.appState.propertyStatusRecord(for: fixture.property.id))
        let badge = fixture.appState.propertyCardBadgeModel(for: fixture.property.id)
        XCTAssertFalse(badge.showDraft)
        XCTAssertFalse(badge.showLock)
        XCTAssertEqual(fixture.appState.draftPropertyCount(), 0)
    }

    func testExportedPropertyStatusCacheUpdateClearsPendingExportBadge() throws {
        let fixture = try makeCutoverFixture()
        let sessionID = UUID()
        let pendingRecord = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .pendingExport,
            pendingExportSessionID: sessionID,
            ownerUserID: fixture.userID,
            ownerDeviceID: fixture.appState._debugCurrentDeviceIdentifierForTests()
        )
        let exportedRecord = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .exported,
            lastExportedSessionID: sessionID,
            ownerUserID: nil,
            ownerDeviceID: nil
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([pendingRecord])
        XCTAssertTrue(fixture.appState.propertyCardBadgeModel(for: fixture.property.id).showPendingExport)

        fixture.appState._debugUpdateLocalPropertyStatusCacheAfterExportForTests(
            exportedRecord,
            propertyID: fixture.property.id,
            sessionID: sessionID,
            reason: "test_exported_cache_update"
        )

        let badge = fixture.appState.propertyCardBadgeModel(for: fixture.property.id)
        XCTAssertEqual(fixture.appState.propertyStatusRecord(for: fixture.property.id)?.status, .exported)
        XCTAssertFalse(badge.showPendingExport)
        XCTAssertFalse(badge.showDraft)
        XCTAssertFalse(badge.showLock)
        XCTAssertEqual(fixture.appState.pendingExportCountAcrossProperties(), 0)
    }

    func testRemoteDeliveredPropertyStatusClearsPendingExportPresentationAndEntryBlock() throws {
        let fixture = try makeCutoverFixture()
        let session = try seedCapturedPendingExportSession(
            propertyID: fixture.property.id,
            localStore: fixture.localStore
        )
        fixture.appState.refreshPropertySessionState(propertyID: fixture.property.id)
        let pendingRecord = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .pendingExport,
            pendingExportSessionID: session.id,
            ownerUserID: fixture.userID,
            ownerDeviceID: fixture.appState._debugCurrentDeviceIdentifierForTests()
        )
        let exportedRecord = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .exported,
            lastExportedSessionID: session.id
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([pendingRecord])
        XCTAssertTrue(fixture.appState.propertyCardBadgeModel(for: fixture.property.id).showPendingExport)
        XCTAssertTrue(fixture.appState.isPendingDelivery(session))

        fixture.appState._debugUpdateLocalPropertyStatusCacheAfterExportForTests(
            exportedRecord,
            propertyID: fixture.property.id,
            sessionID: session.id,
            reason: "test_remote_delivered_state"
        )

        let badge = fixture.appState.propertyCardBadgeModel(for: fixture.property.id)
        let entry = fixture.appState.evaluatePropertyStatusEntryPreflight(
            propertyID: fixture.property.id,
            context: "test_remote_delivered_state"
        )
        let refreshed = try XCTUnwrap(fixture.appState.sessions(for: fixture.property.id).first { $0.id == session.id })
        XCTAssertFalse(badge.showPendingExport)
        XCTAssertFalse(badge.showLock)
        XCTAssertEqual(entry?.decision, "allow")
        XCTAssertEqual(entry?.reason, "status_exported")
        XCTAssertFalse(fixture.appState.isPendingDelivery(refreshed))
        XCTAssertNotNil(refreshed.exportedAt)
        XCTAssertNotNil(refreshed.firstDeliveredAt)
    }

    func testDeliveryExportClearsRemoteDevicePendingExportLock() throws {
        let fixture = try makeCutoverFixture()
        let session = try seedCapturedPendingExportSession(
            propertyID: fixture.property.id,
            localStore: fixture.localStore
        )
        fixture.appState.refreshPropertySessionState(propertyID: fixture.property.id)
        let pendingRecord = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .pendingExport,
            pendingExportSessionID: session.id,
            ownerUserID: fixture.userID,
            ownerDeviceID: "device-a-origin"
        )
        let exportedRecord = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .exported,
            lastExportedSessionID: session.id
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([pendingRecord])
        XCTAssertTrue(fixture.appState.propertyCardBadgeModel(for: fixture.property.id).showPendingExport)
        XCTAssertEqual(
            fixture.appState.evaluatePropertyStatusEntryPreflight(propertyID: fixture.property.id)?.block?.blockContext,
            "pending_export"
        )

        fixture.appState._debugUpdateLocalPropertyStatusCacheAfterExportForTests(
            exportedRecord,
            propertyID: fixture.property.id,
            sessionID: session.id,
            reason: "test_remote_pending_export_cleared"
        )

        let badge = fixture.appState.propertyCardBadgeModel(for: fixture.property.id)
        let entry = fixture.appState.evaluatePropertyStatusEntryPreflight(propertyID: fixture.property.id)
        XCTAssertFalse(badge.showPendingExport)
        XCTAssertFalse(badge.showLock)
        XCTAssertEqual(entry?.decision, "allow")
        XCTAssertEqual(entry?.reason, "status_exported")
        XCTAssertNil(entry?.block)
    }

    func testBadgeAndPendingDeliveryPreflightCannotDisagreeForExportedStatus() throws {
        let fixture = try makeCutoverFixture()
        let session = try seedCapturedPendingExportSession(
            propertyID: fixture.property.id,
            localStore: fixture.localStore
        )
        fixture.appState.refreshPropertySessionState(propertyID: fixture.property.id)
        let exportedRecord = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .exported,
            lastExportedSessionID: session.id
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([exportedRecord])

        let badge = fixture.appState.propertyCardBadgeModel(for: fixture.property.id)
        let refreshed = try XCTUnwrap(fixture.appState.sessions(for: fixture.property.id).first { $0.id == session.id })
        XCTAssertFalse(badge.showPendingExport)
        XCTAssertFalse(fixture.appState.isPendingDelivery(refreshed))
        XCTAssertEqual(fixture.appState.latestPendingExportSession(for: fixture.property.id)?.id, nil)
        XCTAssertEqual(fixture.appState.pendingExportCountAcrossProperties(), 0)
    }

    func testForegroundRefreshKeepsRemoteDeliveredStateConsistent() throws {
        let fixture = try makeCutoverFixture()
        let session = try seedCapturedPendingExportSession(
            propertyID: fixture.property.id,
            localStore: fixture.localStore
        )
        fixture.appState.refreshPropertySessionState(propertyID: fixture.property.id)
        let exportedRecord = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .exported,
            lastExportedSessionID: session.id
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([exportedRecord])
        fixture.appState._debugRunForegroundCacheRefreshForTests()

        let badge = fixture.appState.propertyCardBadgeModel(for: fixture.property.id)
        let entry = fixture.appState.evaluatePropertyStatusEntryPreflight(propertyID: fixture.property.id)
        let refreshed = try XCTUnwrap(fixture.appState.sessions(for: fixture.property.id).first { $0.id == session.id })
        XCTAssertFalse(badge.showPendingExport)
        XCTAssertFalse(fixture.appState.isPendingDelivery(refreshed))
        XCTAssertEqual(entry?.decision, "allow")
        XCTAssertNotNil(refreshed.firstDeliveredAt)
    }

    func testPersistentDataReconciliationDoesNotRecurseOrLoop() async throws {
        let fixture = try makeCutoverFixture()
        await stabilizeAsyncFixtureAuthContext(fixture)
        let session = try seedCapturedPendingExportSession(
            propertyID: fixture.property.id,
            localStore: fixture.localStore
        )
        fixture.appState.refreshPropertySessionState(propertyID: fixture.property.id)
        let exportedRecord = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .exported,
            lastExportedSessionID: session.id
        )
        fixture.appState._debugReplacePropertyStatusCacheWithoutReconcileForTests([exportedRecord])

        fixture.appState._debugRunForegroundCacheRefreshForTests()

        let writesAfterConvergence = fixture.appState._debugDeliveredSessionStateReconciliationWriteCountForTests()
        let refreshed = try XCTUnwrap(deliveredSession(session.id, propertyID: fixture.property.id, localStore: fixture.localStore))
        XCTAssertEqual(writesAfterConvergence, 1)
        XCTAssertNotNil(refreshed.firstDeliveredAt)

        fixture.appState._debugRunForegroundCacheRefreshForTests()

        XCTAssertEqual(fixture.appState._debugDeliveredSessionStateReconciliationWriteCountForTests(), writesAfterConvergence)
    }

    func testForegroundRefreshCompletesWithoutHanging() throws {
        let fixture = try makeCutoverFixture()
        let session = try seedCapturedPendingExportSession(
            propertyID: fixture.property.id,
            localStore: fixture.localStore
        )
        fixture.appState.refreshPropertySessionState(propertyID: fixture.property.id)
        let exportedRecord = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .exported,
            lastExportedSessionID: session.id
        )
        fixture.appState._debugReplacePropertyStatusCacheWithoutReconcileForTests([exportedRecord])

        fixture.appState._debugRunForegroundCacheRefreshForTests()

        let refreshed = try XCTUnwrap(fixture.appState.sessions(for: fixture.property.id).first { $0.id == session.id })
        let badge = fixture.appState.propertyCardBadgeModel(for: fixture.property.id)
        XCTAssertNotNil(refreshed.firstDeliveredAt)
        XCTAssertFalse(badge.showPendingExport)
        XCTAssertFalse(badge.showLock)
        XCTAssertLessThanOrEqual(fixture.appState._debugDeliveredSessionStateReconciliationWriteCountForTests(), 1)
    }

    func testDeviceBStartupConvergesDeliveredStateWithoutRepeatedWrites() async throws {
        let fixture = try makeCutoverFixture()
        await stabilizeAsyncFixtureAuthContext(fixture)
        let session = try seedCapturedPendingExportSession(
            propertyID: fixture.property.id,
            localStore: fixture.localStore
        )
        fixture.appState.refreshPropertySessionState(propertyID: fixture.property.id)
        let exportedRecord = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .exported,
            lastExportedSessionID: session.id
        )
        fixture.appState._debugReplacePropertyStatusCacheWithoutReconcileForTests([exportedRecord])

        fixture.appState._debugRunForegroundCacheRefreshForTests()
        fixture.appState._debugSchedulePersistentDataCacheRefreshForTests()
        await yieldMainActor(times: 8)

        let writesAfterStartup = fixture.appState._debugDeliveredSessionStateReconciliationWriteCountForTests()
        let visibleSession = await waitForVisibleSession(
            session.id,
            propertyID: fixture.property.id,
            appState: fixture.appState
        )
        let refreshed = try XCTUnwrap(visibleSession)
        XCTAssertEqual(writesAfterStartup, 1)
        XCTAssertNotNil(refreshed.exportedAt)
        XCTAssertNotNil(refreshed.firstDeliveredAt)
        XCTAssertEqual(fixture.appState.evaluatePropertyStatusEntryPreflight(propertyID: fixture.property.id)?.decision, "allow")

        fixture.appState._debugRunForegroundCacheRefreshForTests()
        fixture.appState._debugSchedulePersistentDataCacheRefreshForTests()
        await yieldMainActor(times: 8)

        XCTAssertEqual(fixture.appState._debugDeliveredSessionStateReconciliationWriteCountForTests(), writesAfterStartup)
    }

    func testOccupancyLockRemainsIndependentFromStalePendingSession() throws {
        let fixture = try makeCutoverFixture()
        let session = try seedCapturedPendingExportSession(
            propertyID: fixture.property.id,
            localStore: fixture.localStore
        )
        fixture.appState.refreshPropertySessionState(propertyID: fixture.property.id)
        let occupiedRecord = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .occupied,
            activeSessionID: UUID(),
            ownerUserID: UUID(),
            ownerDeviceID: "other-device"
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([occupiedRecord])

        let badge = fixture.appState.propertyCardBadgeModel(for: fixture.property.id)
        let entry = fixture.appState.evaluatePropertyStatusEntryPreflight(propertyID: fixture.property.id)
        XCTAssertFalse(badge.showPendingExport)
        XCTAssertTrue(badge.showLock)
        XCTAssertFalse(fixture.appState.isPendingDelivery(session))
        XCTAssertEqual(entry?.decision, "block")
        XCTAssertEqual(entry?.block?.blockContext, "occupied")
    }

    func testPropertyStatusBadgeIgnoresLegacyOccupancyWhenRowExists() throws {
        let fixture = try makeCutoverFixture()
        fixture.appState._debugSetPropertySessionOccupancyForTests(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            occupiedByUserID: UUID(),
            occupiedByDeviceID: "legacy-other-device",
            occupiedAt: Date()
        )
        let exportedRecord = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .exported,
            lastExportedSessionID: UUID()
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([exportedRecord])

        let badge = fixture.appState.propertyCardBadgeModel(for: fixture.property.id)

        XCTAssertEqual(badge.badgeSource, "property_status")
        XCTAssertFalse(badge.showDraft)
        XCTAssertFalse(badge.showLock)
        XCTAssertFalse(badge.showPendingExport)
        XCTAssertEqual(fixture.appState.draftPropertyCount(), 0)
        XCTAssertEqual(fixture.appState.pendingExportCountAcrossProperties(), 0)
    }

    func testExportedPropertyStatusCacheUpdateIgnoresNonExportedReturnedRow() throws {
        let fixture = try makeCutoverFixture()
        let sessionID = UUID()
        let pendingRecord = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .pendingExport,
            pendingExportSessionID: sessionID,
            ownerUserID: fixture.userID,
            ownerDeviceID: fixture.appState._debugCurrentDeviceIdentifierForTests()
        )
        let nonExportedReturnedRecord = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .draft,
            draftSessionID: UUID(),
            ownerUserID: fixture.userID,
            ownerDeviceID: fixture.appState._debugCurrentDeviceIdentifierForTests()
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([pendingRecord])

        fixture.appState._debugUpdateLocalPropertyStatusCacheAfterExportForTests(
            nonExportedReturnedRecord,
            propertyID: fixture.property.id,
            sessionID: sessionID,
            reason: "test_reject_non_exported_cache_update"
        )

        let badge = fixture.appState.propertyCardBadgeModel(for: fixture.property.id)
        XCTAssertEqual(fixture.appState.propertyStatusRecord(for: fixture.property.id)?.status, .pendingExport)
        XCTAssertTrue(badge.showPendingExport)
        XCTAssertEqual(fixture.appState.pendingExportCountAcrossProperties(), 1)
    }

    func testPropertyStatusEntryBlockUsesFriendlyOwnerDescriptionWhenAvailable() throws {
        let fixture = try makeCutoverFixture()
        let ownerID = UUID()
        fixture.appState._debugSetActiveOrganizationMembersForTests([
            OrganizationAccessMember(
                id: ownerID,
                email: "owner@example.com",
                fullName: "Morgan Owner",
                role: "member",
                accessScope: "organization"
            )
        ])
        let record = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .draft,
            draftSessionID: UUID(),
            ownerUserID: ownerID,
            ownerDeviceID: "owner-device-abcdef"
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([record])

        let decision = fixture.appState.evaluatePropertyStatusEntryPreflight(propertyID: fixture.property.id)

        XCTAssertEqual(decision?.decision, "block")
        XCTAssertEqual(decision?.block?.ownerDescription, "Morgan Owner • device owner-de")
    }

    func testPropertyStatusEntryBlockUsesShortFriendlyFallbackOwnerDescription() throws {
        let fixture = try makeCutoverFixture()
        let ownerID = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
        let record = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .occupied,
            activeSessionID: UUID(),
            ownerUserID: ownerID,
            ownerDeviceID: "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([record])

        let decision = fixture.appState.evaluatePropertyStatusEntryPreflight(propertyID: fixture.property.id)

        XCTAssertEqual(decision?.decision, "block")
        XCTAssertEqual(
            decision?.block?.ownerDescription,
            "another signed-in user (11111111) • device aaaaaaaa"
        )
        XCTAssertFalse(decision?.block?.ownerDescription.contains(ownerID.uuidString) ?? true)
    }

    func testPropertyStatusEntryBlockUsesSignedInFallbackWhenUserUnknown() throws {
        let fixture = try makeCutoverFixture()
        let record = makeStatusRecord(
            propertyID: fixture.property.id,
            orgID: fixture.orgID,
            status: .occupied,
            activeSessionID: UUID(),
            ownerUserID: nil,
            ownerDeviceID: "bbbbbbbb-cccc-dddd-eeee-ffffffffffff"
        )
        fixture.appState._debugReplacePropertyStatusCacheForTests([record])

        let decision = fixture.appState.evaluatePropertyStatusEntryPreflight(propertyID: fixture.property.id)

        XCTAssertEqual(decision?.decision, "block")
        XCTAssertEqual(decision?.block?.ownerDescription, "another signed-in user on device bbbbbbbb")
    }

    func testSessionEntryBlockMessageMapsPropertyStatusContext() throws {
        XCTAssertEqual(
            AppState.sessionEntryBlockMessage(
                for: AppState.SessionEntryCoordinationBlock(
                    ownerDescription: "owner@example.com",
                    lockedAt: Date(),
                    blockContext: "occupied"
                )
            ),
            "Locked by: owner@example.com"
        )
        XCTAssertEqual(
            AppState.sessionEntryBlockMessage(
                for: AppState.SessionEntryCoordinationBlock(
                    ownerDescription: "owner@example.com",
                    lockedAt: Date(),
                    blockContext: "draft"
                )
            ),
            "Draft in progress by: owner@example.com"
        )
        XCTAssertEqual(
            AppState.sessionEntryBlockMessage(
                for: AppState.SessionEntryCoordinationBlock(
                    ownerDescription: "owner@example.com",
                    lockedAt: Date(timeIntervalSinceReferenceDate: 809_255_700),
                    blockContext: "pending_export"
                ),
                lockedAtFormatter: { _ in "Aug 19, 9:15 AM" }
            ),
            "Locked by: owner@example.com"
        )
        XCTAssertEqual(
            AppState.sessionEntryBlockMessage(
                for: AppState.SessionEntryCoordinationBlock(
                    ownerDescription: "another user",
                    lockedAt: nil,
                    blockContext: "pending_export"
                ),
                lockedAtFormatter: { _ in "Aug 19, 9:15 AM" }
            ),
            "Locked by: another user"
        )
        XCTAssertEqual(
            AppState.sessionEntryBlockMessage(
                for: AppState.SessionEntryCoordinationBlock(
                    ownerDescription: AppState.coordinationUnavailableLockMessage,
                    lockedAt: nil,
                    blockContext: "verification_failed"
                )
            ),
            AppState.coordinationUnavailableLockMessage
        )
    }

    func testStartSessionUsesPreferredLightweightEntrySessionIDForNewShell() throws {
        let fixture = try makeCutoverFixture()
        fixture.appState.selectProperty(id: fixture.property.id)

        let preferredID = UUID()
        let session = try XCTUnwrap(
            fixture.appState.startSession(
                skipPropertyStatusPreflight: true,
                preferredNewSessionID: preferredID
            )
        )

        XCTAssertEqual(session.id, preferredID)
        XCTAssertEqual(fixture.appState.currentSession?.id, preferredID)
    }

    func testLightweightEntryStatusOverrideReturnsClaimResult() async throws {
        let fixture = try makeCutoverFixture()
        let targetSessionID = UUID()
        fixture.appState._debugSetLightweightPropertyEntryStatusOverrideForTests { propertyID, sessionID, deviceID in
            XCTAssertEqual(propertyID, fixture.property.id)
            XCTAssertEqual(sessionID, targetSessionID)
            XCTAssertFalse(deviceID.isEmpty)
            return AppState.LightweightPropertyEntryStatus(
                entryState: .unlockedAndClaimed,
                propertyID: propertyID,
                lockSessionID: sessionID,
                lockedByUserID: fixture.userID,
                lockedByEmail: "entry-a@example.com",
                lockedByDeviceID: deviceID,
                lockedAt: Date(),
                updatedAt: Date(),
                serverTimestamp: Date(),
                lockAgeSeconds: 0,
                requiresFallback: false,
                reason: "claimed_from_idle"
            )
        }

        let status = await fixture.appState.evaluateLightweightPropertyEntryStatus(
            propertyID: fixture.property.id,
            targetSessionID: targetSessionID
        )

        XCTAssertEqual(status?.entryState, .unlockedAndClaimed)
        XCTAssertEqual(status?.lockSessionID, targetSessionID)
        XCTAssertFalse(status?.requiresFallback ?? true)
    }

    func testResumedCameraRejectsAnotherDeviceOrSessionClaim() {
        let propertyID = UUID()
        let sessionID = UUID()
        let ownStatus = AppState.LightweightPropertyEntryStatus(
            entryState: .lockedByCurrentUser,
            propertyID: propertyID,
            lockSessionID: sessionID,
            lockedByUserID: UUID(),
            lockedByEmail: nil,
            lockedByDeviceID: "iphone-a",
            lockedAt: Date(),
            updatedAt: Date(),
            serverTimestamp: Date(),
            lockAgeSeconds: 0,
            requiresFallback: false,
            reason: "current_user_occupied"
        )
        XCTAssertEqual(AppState.fastRuntimeClaimVerification(
            status: ownStatus, sessionID: sessionID, deviceID: "iphone-a"
        ), .owned)
        XCTAssertEqual(AppState.fastRuntimeClaimVerification(
            status: ownStatus, sessionID: UUID(), deviceID: "iphone-a"
        ), .transferred)
        XCTAssertEqual(AppState.fastRuntimeClaimVerification(
            status: ownStatus, sessionID: sessionID, deviceID: "android-b"
        ), .transferred)
        let otherStatus = AppState.LightweightPropertyEntryStatus(
            entryState: .lockedByOtherUser,
            propertyID: propertyID,
            lockSessionID: UUID(),
            lockedByUserID: UUID(),
            lockedByEmail: nil,
            lockedByDeviceID: "android-b",
            lockedAt: Date(),
            updatedAt: Date(),
            serverTimestamp: Date(),
            lockAgeSeconds: 0,
            requiresFallback: false,
            reason: "other_user_occupied"
        )
        XCTAssertEqual(AppState.fastRuntimeClaimVerification(
            status: otherStatus, sessionID: sessionID, deviceID: "iphone-a"
        ), .transferred)
    }

    func testLightweightCurrentUserOccupiedMissingLocalShellCanRebuild() throws {
        let fixture = try makeCutoverFixture()
        let sessionID = UUID()
        let status = AppState.LightweightPropertyEntryStatus(
            entryState: .lockedByCurrentUser,
            propertyID: fixture.property.id,
            lockSessionID: sessionID,
            lockedByUserID: fixture.userID,
            lockedByEmail: "entry-a@example.com",
            lockedByDeviceID: "other-device",
            lockedAt: Date(),
            updatedAt: Date(),
            serverTimestamp: Date(),
            lockAgeSeconds: 0,
            requiresFallback: false,
            reason: "current_user_occupied"
        )

        XCTAssertTrue(
            fixture.appState.canRebuildMissingLocalShellFromLightweightCurrentUserLock(
                status,
                propertyID: fixture.property.id
            )
        )
    }

    func testLightweightCurrentUserDraftMissingLocalShellDoesNotRebuild() throws {
        let fixture = try makeCutoverFixture()
        let status = AppState.LightweightPropertyEntryStatus(
            entryState: .lockedByCurrentUser,
            propertyID: fixture.property.id,
            lockSessionID: UUID(),
            lockedByUserID: fixture.userID,
            lockedByEmail: "entry-a@example.com",
            lockedByDeviceID: "other-device",
            lockedAt: Date(),
            updatedAt: Date(),
            serverTimestamp: Date(),
            lockAgeSeconds: 0,
            requiresFallback: false,
            reason: "current_user_draft"
        )

        XCTAssertFalse(
            fixture.appState.canRebuildMissingLocalShellFromLightweightCurrentUserLock(
                status,
                propertyID: fixture.property.id
            )
        )
    }

    func testLightweightOtherUserLockDoesNotRebuildMissingLocalShell() throws {
        let fixture = try makeCutoverFixture()
        let status = AppState.LightweightPropertyEntryStatus(
            entryState: .lockedByOtherUser,
            propertyID: fixture.property.id,
            lockSessionID: UUID(),
            lockedByUserID: UUID(),
            lockedByEmail: "entry-b@example.com",
            lockedByDeviceID: "other-device",
            lockedAt: Date(),
            updatedAt: Date(),
            serverTimestamp: Date(),
            lockAgeSeconds: 0,
            requiresFallback: false,
            reason: "other_user_occupied"
        )

        XCTAssertFalse(
            fixture.appState.canRebuildMissingLocalShellFromLightweightCurrentUserLock(
                status,
                propertyID: fixture.property.id
            )
        )
    }

    func testFastEntrySessionTypeAppliesInMemoryWithoutChangingSessionIdentity() throws {
        let fixture = try makeCutoverFixture()
        fixture.appState.selectProperty(id: fixture.property.id)
        let sessionID = UUID()
        let session = try XCTUnwrap(
            fixture.appState.rebuildLightweightCurrentUserSessionShell(
                propertyID: fixture.property.id,
                sessionID: sessionID,
                sessionType: .fullDocumentation
            )
        )

        XCTAssertEqual(session.id, sessionID)
        XCTAssertEqual(session.sessionType, .fullDocumentation)

        let updated = try XCTUnwrap(fixture.appState.applyCurrentSessionTypeForFastEntry(.punchlistVisit))
        XCTAssertEqual(updated.id, sessionID)
        XCTAssertEqual(updated.sessionType, .punchlistVisit)
        XCTAssertEqual(fixture.appState.currentSession?.id, sessionID)
        XCTAssertEqual(fixture.appState.currentSession?.sessionType, .punchlistVisit)
    }

    private struct CutoverFixture {
        let localStore: LocalStore
        let appState: AppState
        let orgID: UUID
        let userID: UUID
        let property: Property
    }

    private func makeCutoverFixture() throws -> CutoverFixture {
        let suiteName = "Phase2C27FZ4PropertyStatusCutover-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName) ?? .standard
        defaults.removePersistentDomain(forName: suiteName)
        defaults.set(true, forKey: "supabase_enabled")
        defaults.set(true, forKey: "session_coordination_enabled")

        let storageRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("ScoutCapture-2C27FZ4-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: storageRoot, withIntermediateDirectories: true)
        let localStore = LocalStore(testStorageRootURL: storageRoot)
        let orgID = UUID()
        let userID = UUID()
        _ = try localStore.createOrganization(Organization(id: orgID, name: "Status Cutover Org"))
        let property = try localStore.createProperty(
            Property(orgId: orgID, folderId: "status-cutover", name: "Status Cutover", address: "1 Status Way")
        )
        let appState = AppState(localStore: localStore, userDefaults: defaults, disableCloudBackupForTests: true)
        appState._debugSetOrganizationContextForTests(
            memberships: [
                ActiveOrganizationMembership(id: orgID, name: "Status Cutover Org", role: "owner")
            ],
            activeOrganizationID: orgID,
            ready: true
        )
        appState._debugSetOfflineReplayEnvironmentForTests(
            activeOrganizationID: orgID,
            ready: true,
            clientConfigured: true,
            authenticated: true,
            authenticationReady: true,
            authenticatedUserID: userID
        )
        appState._debugRefreshPropertiesLocallyForTests()
        return CutoverFixture(
            localStore: localStore,
            appState: appState,
            orgID: orgID,
            userID: userID,
            property: property
        )
    }

    private func makeStatusRecord(
        propertyID: UUID,
        orgID: UUID,
        status: AppState.PropertyStatusValue,
        activeSessionID: UUID? = nil,
        draftSessionID: UUID? = nil,
        pendingExportSessionID: UUID? = nil,
        lastExportedSessionID: UUID? = nil,
        ownerUserID: UUID? = nil,
        ownerDeviceID: String? = nil,
        heartbeatAt: Date? = Date(),
        updatedAt: Date = Date(),
        updatedBy: UUID? = nil,
        statusReason: String? = nil
    ) -> AppState.PropertyStatusRecord {
        AppState.PropertyStatusRecord(
            propertyID: propertyID,
            orgID: orgID,
            status: status,
            activeSessionID: activeSessionID,
            draftSessionID: draftSessionID,
            pendingExportSessionID: pendingExportSessionID,
            lastExportedSessionID: lastExportedSessionID,
            ownerUserID: ownerUserID,
            ownerDeviceID: ownerDeviceID,
            heartbeatAt: heartbeatAt,
            updatedAt: updatedAt,
            updatedBy: updatedBy ?? ownerUserID,
            statusReason: statusReason ?? "test:\(status.rawValue)",
            revision: 1
        )
    }

    private func seedCapturedDraft(propertyID: UUID, localStore: LocalStore) throws -> Session {
        let session = try localStore.upsertSession(
            Session(
                id: UUID(),
                propertyID: propertyID,
                startedAt: Date(timeIntervalSinceReferenceDate: 100),
                status: .draft,
                endedAt: nil,
                exportedAt: nil,
                isSealed: false
            )
        )
        try localStore.ensureSessionMetadata(for: session)
        var metadata = try localStore.loadSessionMetadata(propertyID: propertyID, sessionID: session.id)
        metadata.shots = [
            ShotMetadata(
                shotID: UUID(),
                propertyID: propertyID,
                sessionID: session.id,
                createdAt: Date(timeIntervalSinceReferenceDate: 101),
                updatedAt: Date(timeIntervalSinceReferenceDate: 101),
                building: "",
                elevation: "",
                detailType: "",
                angleIndex: 0,
                shotKey: "status-cutover",
                isGuided: false,
                isFlagged: false,
                issueID: nil,
                issueStatus: nil,
                noteText: nil,
                noteCategory: nil,
                originalFilename: "draft.jpg",
                originalRelativePath: "Originals/draft.jpg",
                originalByteSize: 1,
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
        ]
        try localStore.saveSessionMetadataAtomically(propertyID: propertyID, sessionID: session.id, metadata: metadata)
        let originalURL = localStore
            .sessionFolderURL(propertyID: propertyID, sessionID: session.id)
            .appendingPathComponent("Originals/draft.jpg", isDirectory: false)
        try FileManager.default.createDirectory(
            at: originalURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data([0x01]).write(to: originalURL)
        return session
    }

    private func seedCapturedPendingExportSession(propertyID: UUID, localStore: LocalStore) throws -> Session {
        let session = try localStore.upsertSession(
            Session(
                id: UUID(),
                propertyID: propertyID,
                startedAt: Date(timeIntervalSinceReferenceDate: 200),
                status: .completed,
                endedAt: Date(timeIntervalSinceReferenceDate: 220),
                exportedAt: nil,
                isSealed: true,
                firstDeliveredAt: nil,
                reExportExpiresAt: nil
            )
        )
        try localStore.ensureSessionMetadata(for: session)
        var metadata = try localStore.loadSessionMetadata(propertyID: propertyID, sessionID: session.id)
        metadata.shots = [
            ShotMetadata(
                shotID: UUID(),
                propertyID: propertyID,
                sessionID: session.id,
                createdAt: Date(timeIntervalSinceReferenceDate: 201),
                updatedAt: Date(timeIntervalSinceReferenceDate: 201),
                building: "",
                elevation: "",
                detailType: "",
                angleIndex: 0,
                shotKey: "pending-export",
                isGuided: false,
                isFlagged: false,
                issueID: nil,
                issueStatus: nil,
                noteText: nil,
                noteCategory: nil,
                originalFilename: "pending.jpg",
                originalRelativePath: "Originals/pending.jpg",
                originalByteSize: 1,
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
        ]
        try localStore.saveSessionMetadataAtomically(propertyID: propertyID, sessionID: session.id, metadata: metadata)
        let originalURL = localStore
            .sessionFolderURL(propertyID: propertyID, sessionID: session.id)
            .appendingPathComponent("Originals/pending.jpg", isDirectory: false)
        try FileManager.default.createDirectory(
            at: originalURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data([0x01]).write(to: originalURL)
        return session
    }

    private func yieldMainActor(times: Int) async {
        for _ in 0..<times {
            await MainActor.run {}
            await Task.yield()
        }
    }

    private func stabilizeAsyncFixtureAuthContext(_ fixture: CutoverFixture) async {
        applyStableOfflineFixtureContext(fixture)
        await yieldMainActor(times: 4)
        applyStableOfflineFixtureContext(fixture)
    }

    private func applyStableOfflineFixtureContext(_ fixture: CutoverFixture) {
        fixture.appState._debugSetOfflineReplayEnvironmentForTests(
            activeOrganizationID: fixture.orgID,
            ready: true,
            clientConfigured: false,
            authenticated: false,
            authenticationReady: true
        )
        fixture.appState._debugSetOrganizationContextForTests(
            memberships: [
                ActiveOrganizationMembership(id: fixture.orgID, name: "Status Cutover Org", role: "owner")
            ],
            activeOrganizationID: fixture.orgID,
            ready: true
        )
        fixture.appState._debugRefreshPropertiesLocallyForTests()
    }

    private func deliveredSession(
        _ sessionID: UUID,
        propertyID: UUID,
        localStore: LocalStore
    ) throws -> Session? {
        try localStore.fetchSessions(propertyID: propertyID).first { $0.id == sessionID }
    }

    private func waitForVisibleSession(
        _ sessionID: UUID,
        propertyID: UUID,
        appState: AppState,
        timeout: TimeInterval = 2.0
    ) async -> Session? {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let session = appState.sessions(for: propertyID).first(where: { $0.id == sessionID }) {
                return session
            }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        return appState.sessions(for: propertyID).first { $0.id == sessionID }
    }
}
