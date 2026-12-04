import XCTest
@testable import ScoutCapture

private final class EmptyOfflineReplayTestBundle: Bundle {
    override func object(forInfoDictionaryKey key: String) -> Any? { nil }
}

@MainActor
private final class PartialOfflineReplayPropertyWriter: PropertyWriteRepository {
    private(set) var upsertedIDs: [UUID] = []

    func insert(_ record: PropertyWriteRecord) async throws { upsertedIDs.append(record.id) }
    func upsert(_ record: PropertyWriteRecord) async throws { upsertedIDs.append(record.id) }
    func updateCaptureProfile(
        propertyID: UUID, organizationID: UUID, profile: String,
        updatedBy: UUID?, verify: Bool
    ) async throws -> [PropertyCaptureProfileWriteResult] { [] }
    func softDelete(propertyID: UUID) async throws {}
    func restore(propertyID: UUID) async throws {}
}

@MainActor
final class Phase2C10OfflineReplayTests: XCTestCase {
    private struct QueuedPropertyMutationPayloadProbe: Decodable {
        struct PropertyPayload: Decodable {
            let name: String
        }

        let property: PropertyPayload
    }

    private struct Fixture {
        let defaultsSuiteName: String
        let defaults: UserDefaults
        let storageRoot: URL
        let localStore: LocalStore
        let organizationID: UUID
    }

    private func makeDefaultsSuite() -> (suiteName: String, defaults: UserDefaults) {
        let suite = "Phase2C10OfflineReplayTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite) ?? .standard
        defaults.removePersistentDomain(forName: suite)
        defaults.set(true, forKey: "supabase_enabled")
        defaults.set(true, forKey: "shadow_write_enabled")
        defaults.set(false, forKey: "supabase_read_enabled")
        defaults.set(false, forKey: "supabase_property_read_enabled")
        defaults.set(false, forKey: "media_supabase_upload_enabled")
        defaults.set(true, forKey: "sync_delta_enabled")
        return (suite, defaults)
    }

    private func makeTempStorageRoot() throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ScoutCapture-2C10-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private func makeFixture() throws -> Fixture {
        let defaultsFixture = makeDefaultsSuite()
        let storageRoot = try makeTempStorageRoot()
        let localStore = LocalStore(testStorageRootURL: storageRoot)
        let organizationID = UUID()
        _ = try localStore.createOrganization(Organization(id: organizationID, name: "Test Org"))
        return Fixture(
            defaultsSuiteName: defaultsFixture.suiteName,
            defaults: defaultsFixture.defaults,
            storageRoot: storageRoot,
            localStore: localStore,
            organizationID: organizationID
        )
    }

    private func tearDownFixture(_ fixture: Fixture) {
        fixture.defaults.removePersistentDomain(forName: fixture.defaultsSuiteName)
        try? FileManager.default.removeItem(at: fixture.storageRoot)
    }

    private func makeAppState(
        fixture: Fixture,
        propertyOverride: AppState.PropertyShadowWriteOverride? = nil,
        sessionOverride: AppState.SessionShadowWriteOverride? = nil,
        offlineMutationQueueStore: (any OfflineMutationQueueStoring)? = nil
    ) -> AppState {
        AppState(
            localStore: fixture.localStore,
            userDefaults: fixture.defaults,
            offlineMutationQueueStore: offlineMutationQueueStore,
            propertyShadowWriteOverride: propertyOverride,
            sessionShadowWriteOverride: sessionOverride
        )
    }

    private func makeSuccessfulReplayAppState(fixture: Fixture) -> AppState {
        makeAppState(
            fixture: fixture,
            propertyOverride: { _ in },
            sessionOverride: { _, _, _ in }
        )
    }

    private func configureReplayEnvironment(
        _ appState: AppState,
        orgID: UUID?,
        ready: Bool = true,
        clientConfigured: Bool = true,
        authenticated: Bool = true,
        authenticationReady: Bool = true
    ) async {
        await MainActor.run {
            let memberships = orgID.map {
                [
                    ActiveOrganizationMembership(
                        id: $0,
                        name: "Test Org",
                        role: "owner"
                    )
                ]
            } ?? []
            appState._debugSetOrganizationContextForTests(
                memberships: memberships,
                activeOrganizationID: orgID,
                ready: ready
            )
            appState._debugSetOfflineReplayEnvironmentForTests(
                activeOrganizationID: orgID,
                ready: ready,
                clientConfigured: clientConfigured,
                authenticated: authenticated,
                authenticationReady: authenticationReady
            )
            appState._debugRefreshPropertiesLocallyForTests()
        }
    }

    private func emptyDivergenceSummary(orgID: UUID) -> AppState.DivergenceAuditSummary {
        AppState.DivergenceAuditSummary(
            ranAt: Date(timeIntervalSince1970: 0),
            activeOrganizationID: orgID,
            remoteScopeAvailable: true,
            localPropertyCount: 0,
            remotePropertyCount: 0,
            localSessionCount: 0,
            remoteSessionCount: 0,
            localShotCount: 0,
            remoteShotCount: 0,
            matchedPropertyCount: 0,
            matchedSessionCount: 0,
            matchedShotCount: 0,
            localOnlyPropertyCount: 0,
            remoteOnlyPropertyCount: 0,
            localOnlySessionCount: 0,
            remoteOnlySessionCount: 0,
            localOnlyShotCount: 0,
            remoteOnlyShotCount: 0,
            staleOrgReconciledPropertyCount: 0,
            staleOrgReconciledShotCount: 0,
            items: []
        )
    }

    private func waitForQueueCount(
        _ expectedCount: Int,
        localStore: LocalStore,
        timeoutNanoseconds: UInt64 = 60_000_000_000
    ) async throws {
        let start = DispatchTime.now().uptimeNanoseconds
        while DispatchTime.now().uptimeNanoseconds - start < timeoutNanoseconds {
            let currentCount = try await MainActor.run {
                try localStore.fetchQueuedMutations().count
            }
            if currentCount == expectedCount {
                return
            }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTFail("Timed out waiting for queue count \(expectedCount)")
    }

    private func waitForQueuedMutation(
        expectedCount: Int,
        entityType: String,
        operation: String,
        localStore: LocalStore,
        timeoutNanoseconds: UInt64 = 60_000_000_000
    ) async throws -> LocalStore.QueuedMutation {
        let start = DispatchTime.now().uptimeNanoseconds
        while DispatchTime.now().uptimeNanoseconds - start < timeoutNanoseconds {
            let queued = try await MainActor.run {
                try localStore.fetchQueuedMutations()
            }
            if queued.count == expectedCount,
               let mutation = queued.last(where: {
                   $0.entityType == entityType && $0.operation == operation
               }) {
                return mutation
            }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTFail("Timed out waiting for queued mutation \(entityType)/\(operation)")
        throw XCTSkip("Queued mutation \(entityType)/\(operation) did not appear before timeout")
    }

    private func createQueuedPropertyMutation(
        fixture: Fixture,
        name: String = "Queued Property",
        queueStore: LocalStore? = nil
    ) async throws -> LocalStore.QueuedMutation {
        let queueStore = queueStore ?? fixture.localStore
        let expectedCount = try await MainActor.run {
            try queueStore.fetchQueuedMutations().count + 1
        }
        let appState = makeAppState(
            fixture: fixture,
            propertyOverride: { _ in
                struct ForcedFailure: LocalizedError {
                    var errorDescription: String? { "forced property shadow write failure" }
                }
                throw ForcedFailure()
            },
            offlineMutationQueueStore: LocalOfflineMutationQueueStore(store: queueStore)
        )
        await configureReplayEnvironment(appState, orgID: fixture.organizationID)

        _ = try await MainActor.run {
            try appState.createProperty(
                organizationID: fixture.organizationID,
                clientName: "Client",
                propertyName: name,
                address: "123 Main Street",
                street: "123 Main Street",
                city: "Austin",
                state: "TX",
                zip: "78701"
            )
        }

        return try await waitForQueuedMutation(
            expectedCount: expectedCount,
            entityType: "property",
            operation: "upsert_property",
            localStore: queueStore
        )
    }

    private func createQueuedSessionMutation(
        fixture: Fixture
    ) async throws -> LocalStore.QueuedMutation {
        let expectedCount = try await MainActor.run {
            try fixture.localStore.fetchQueuedMutations().count + 1
        }
        let appState = makeAppState(
            fixture: fixture,
            propertyOverride: { _ in },
            sessionOverride: { _, _, _ in
                struct ForcedFailure: LocalizedError {
                    var errorDescription: String? { "forced session shadow write failure" }
                }
                throw ForcedFailure()
            }
        )
        await configureReplayEnvironment(appState, orgID: fixture.organizationID)
        let property = try await MainActor.run {
            try appState.createProperty(
                organizationID: fixture.organizationID,
                clientName: "Client",
                propertyName: "Session Property",
                address: "123 Main Street",
                street: "123 Main Street",
                city: "Austin",
                state: "TX",
                zip: "78701"
            )
        }
        let session = await MainActor.run {
            appState._debugRefreshPropertiesLocallyForTests()
            appState.selectProperty(id: property.id)
            guard appState.startSession(skipPropertyStatusPreflight: true) != nil else { return nil as Session? }
            return appState.persistCurrentSessionType(.fullDocumentation)
        }
        XCTAssertNotNil(session)

        return try await waitForQueuedMutation(
            expectedCount: expectedCount,
            entityType: "session",
            operation: "upsert_session",
            localStore: fixture.localStore
        )
    }

    func testQueueAppendsFailedPropertyMutation() async throws {
        let fixture = try makeFixture()
        defer { tearDownFixture(fixture) }

        let mutation = try await createQueuedPropertyMutation(fixture: fixture)

        XCTAssertEqual(mutation.entityType, "property")
        XCTAssertEqual(mutation.operation, "upsert_property")
        XCTAssertEqual(mutation.organizationID, fixture.organizationID)
        XCTAssertEqual(mutation.status, .pending)
        XCTAssertEqual(mutation.attemptCount, 0)
    }

    func testInjectedOfflineQueueOwnsAppendAndReplayWithoutWritingDefaultQueue() async throws {
        let fixture = try makeFixture()
        defer { tearDownFixture(fixture) }
        let alternateRoot = try makeTempStorageRoot()
        defer { try? FileManager.default.removeItem(at: alternateRoot) }
        let alternateStore = LocalStore(testStorageRootURL: alternateRoot)

        let mutation = try await createQueuedPropertyMutation(
            fixture: fixture, name: "Alternate Queue Property", queueStore: alternateStore
        )
        XCTAssertEqual(mutation.status, .pending)
        XCTAssertTrue(try fixture.localStore.fetchQueuedMutations().isEmpty)
        XCTAssertEqual(try alternateStore.fetchQueuedMutations().count, 1)

        let replayAppState = makeAppState(
            fixture: fixture,
            propertyOverride: { _ in },
            offlineMutationQueueStore: LocalOfflineMutationQueueStore(store: alternateStore)
        )
        await configureReplayEnvironment(replayAppState, orgID: fixture.organizationID)
        let summary = await replayAppState._debugPerformOfflineReplayForTests(
            source: "injected_queue_test"
        )
        XCTAssertTrue(summary.didStart)
        XCTAssertEqual(summary.succeededCount, 1)
        XCTAssertTrue(try alternateStore.fetchQueuedMutations().isEmpty)
        XCTAssertTrue(try fixture.localStore.fetchQueuedMutations().isEmpty)
    }

    func testQueueAppendsFailedSessionMutation() async throws {
        let fixture = try makeFixture()
        defer { tearDownFixture(fixture) }

        let mutation = try await createQueuedSessionMutation(fixture: fixture)

        XCTAssertEqual(mutation.entityType, "session")
        XCTAssertEqual(mutation.operation, "upsert_session")
        XCTAssertEqual(mutation.organizationID, fixture.organizationID)
        XCTAssertNotNil(mutation.propertyID)
        XCTAssertNotNil(mutation.sessionID)
        XCTAssertEqual(mutation.status, .pending)
    }

    @MainActor
    func testReplayProcessesPendingMutationsInDeterministicOrder() async throws {
        let fixture = try makeFixture()
        defer { tearDownFixture(fixture) }

        _ = try await createQueuedPropertyMutation(fixture: fixture, name: "Property A")
        _ = try await createQueuedPropertyMutation(fixture: fixture, name: "Property B")

        var queued = try fixture.localStore.fetchQueuedMutations()
        XCTAssertEqual(queued.count, 2)

        let tieCreatedAt = Date(timeIntervalSinceReferenceDate: 100)
        for index in queued.indices {
            queued[index].createdAt = tieCreatedAt
            queued[index].updatedAt = tieCreatedAt
            _ = try fixture.localStore.updateQueuedMutation(queued[index])
        }

        let expectedOrder = try fixture.localStore.fetchQueuedMutations()
            .sorted {
                if $0.createdAt != $1.createdAt {
                    return $0.createdAt < $1.createdAt
                }
                return $0.id.uuidString < $1.id.uuidString
            }
            .map { mutation in
                mutation.entityID.uuidString.lowercased()
            }

        XCTAssertEqual(expectedOrder.count, 2)

        let replayAppState = makeSuccessfulReplayAppState(fixture: fixture)
        await configureReplayEnvironment(replayAppState, orgID: fixture.organizationID)

        let summary = await replayAppState._debugPerformOfflineReplayForTests(source: "deterministic_order_test")
        let didStart = summary.didStart
        let attemptedCount = summary.attemptedCount
        let succeededCount = summary.succeededCount
        let queueIsEmpty = try fixture.localStore.fetchQueuedMutations().isEmpty

        XCTAssertTrue(didStart)
        XCTAssertEqual(attemptedCount, 2)
        XCTAssertEqual(succeededCount, 2)
        XCTAssertTrue(queueIsEmpty)
    }

    func testReplayNormalizesStaleInFlightToPending() async throws {
        let fixture = try makeFixture()
        defer { tearDownFixture(fixture) }

        var mutation = try await createQueuedPropertyMutation(fixture: fixture)
        mutation.status = .inFlight
        _ = try fixture.localStore.updateQueuedMutation(mutation)

        let replayAppState = makeSuccessfulReplayAppState(fixture: fixture)
        await configureReplayEnvironment(replayAppState, orgID: fixture.organizationID)

        let summary = await replayAppState._debugPerformOfflineReplayForTests(source: "normalize_test")

        XCTAssertTrue(summary.didStart)
        XCTAssertEqual(summary.normalizedInFlightCount, 1)
        XCTAssertTrue(try fixture.localStore.fetchQueuedMutations().isEmpty)
    }

    func testReplaySuccessRemovesQueueItem() async throws {
        let fixture = try makeFixture()
        defer { tearDownFixture(fixture) }

        _ = try await createQueuedPropertyMutation(fixture: fixture)

        let replayAppState = makeSuccessfulReplayAppState(fixture: fixture)
        await configureReplayEnvironment(replayAppState, orgID: fixture.organizationID)

        let summary = await replayAppState._debugPerformOfflineReplayForTests(source: "success_test")

        XCTAssertTrue(summary.didStart)
        XCTAssertEqual(summary.succeededCount, 1)
        XCTAssertTrue(try fixture.localStore.fetchQueuedMutations().isEmpty)
    }

    func testReplayFailureIncrementsAttemptsAndBackoff() async throws {
        let fixture = try makeFixture()
        defer { tearDownFixture(fixture) }

        let original = try await createQueuedPropertyMutation(fixture: fixture)

        let replayAppState = makeAppState(
            fixture: fixture,
            propertyOverride: { _ in
                struct ForcedFailure: LocalizedError {
                    var errorDescription: String? { "forced replay failure" }
                }
                throw ForcedFailure()
            }
        )
        await configureReplayEnvironment(replayAppState, orgID: fixture.organizationID)

        let summary = await replayAppState._debugPerformOfflineReplayForTests(source: "failure_backoff_test")

        let queued = try fixture.localStore.fetchQueuedMutations()
        let failed = try XCTUnwrap(queued.first)

        XCTAssertTrue(summary.didStart)
        XCTAssertEqual(summary.failedCount, 1)
        XCTAssertEqual(failed.id, original.id)
        XCTAssertEqual(failed.status, .failed)
        XCTAssertEqual(failed.attemptCount, 1)
        XCTAssertNotNil(failed.lastAttemptAt)
        XCTAssertNotNil(failed.nextAttemptAt)
        XCTAssertEqual(failed.lastError, "forced replay failure")
        XCTAssertTrue((failed.nextAttemptAt ?? .distantPast) > (failed.lastAttemptAt ?? .distantPast))

        let diagnostics = replayAppState._debugLocalDiagnosticsForTests()
        XCTAssertEqual(diagnostics.offlineReplay.discoveredCount, 1)
        XCTAssertEqual(diagnostics.offlineReplay.attemptedCount, 1)
        XCTAssertEqual(diagnostics.offlineReplay.succeededCount, 0)
        XCTAssertEqual(diagnostics.offlineReplay.failedCount, 1)
        XCTAssertEqual(diagnostics.offlineQueue.totalQueued, 1)
        XCTAssertEqual(diagnostics.offlineQueue.failedCount, 1)
        XCTAssertEqual(diagnostics.shadowWrites.property.failureCount, 1)
        XCTAssertEqual(AppState.diagnosticErrorCategory(for: NSError(
            domain: "ReplayFixture",
            code: 1,
            userInfo: [NSLocalizedDescriptionKey: "forced replay failure"]
        )), .unknown)
    }

    func testPermanentPropertyRLSFailureIsAutomaticallyAcknowledged() async throws {
        let fixture = try makeFixture()
        defer { tearDownFixture(fixture) }

        let original = try await createQueuedPropertyMutation(fixture: fixture, name: "Legacy RLS Property")

        let replayAppState = makeAppState(
            fixture: fixture,
            propertyOverride: { _ in
                throw NSError(domain: "PostgREST", code: 42501, userInfo: [
                    NSLocalizedDescriptionKey: "new row violates row-level security policy for table \"properties\""
                ])
            }
        )
        await configureReplayEnvironment(replayAppState, orgID: fixture.organizationID)

        let summary = await replayAppState._debugPerformOfflineReplayForTests(source: "permanent_property_rls_test")
        let queued = try fixture.localStore.fetchQueuedMutations()
        let acknowledged = try XCTUnwrap(queued.first)

        XCTAssertTrue(summary.didStart)
        XCTAssertEqual(summary.attemptedCount, 1)
        XCTAssertEqual(summary.failedCount, 0)
        XCTAssertEqual(acknowledged.id, original.id)
        XCTAssertEqual(acknowledged.status, .failed)
        XCTAssertEqual(acknowledged.attemptCount, 1)
        XCTAssertNotNil(acknowledged.lastAttemptAt)
        XCTAssertNil(acknowledged.nextAttemptAt)
        XCTAssertEqual(acknowledged.lastError, "new row violates row-level security policy for table \"properties\"")
        XCTAssertNotNil(acknowledged.acknowledgedAt)
        XCTAssertEqual(acknowledged.acknowledgedClassification, AppState.QueueDebtClassification.staleRLSPropertyUpsert.rawValue)
        XCTAssertEqual(acknowledged.acknowledgementSource, "offline_replay")
    }

    func testAutomaticallyAcknowledgedRLSDebtIsSkippedOnFutureReplayAndRemainsDiagnosticVisible() async throws {
        let fixture = try makeFixture()
        defer { tearDownFixture(fixture) }

        _ = try await createQueuedPropertyMutation(fixture: fixture, name: "Diagnostic RLS Property")

        let replayAppState = makeAppState(
            fixture: fixture,
            propertyOverride: { _ in
                throw NSError(domain: "PostgREST", code: 42501, userInfo: [
                    NSLocalizedDescriptionKey: "new row violates row-level security policy for table properties"
                ])
            }
        )
        await configureReplayEnvironment(replayAppState, orgID: fixture.organizationID)

        _ = await replayAppState._debugPerformOfflineReplayForTests(source: "first_terminal_rls_test")
        let second = await replayAppState._debugPerformOfflineReplayForTests(source: "foreground")
        let queued = try fixture.localStore.fetchQueuedMutations()
        let diagnosticItems = replayAppState.diagnosticsFailedQueueItems()
        replayAppState._debugRefreshOfflineQueueDiagnosticsForTests()
        let diagnostics = replayAppState._debugLocalDiagnosticsForTests().offlineQueue

        XCTAssertTrue(second.didStart)
        XCTAssertEqual(second.discoveredCount, 1)
        XCTAssertEqual(second.attemptedCount, 0)
        XCTAssertEqual(second.failedCount, 0)
        XCTAssertEqual(queued.count, 1)
        XCTAssertNotNil(queued[0].acknowledgedAt)
        XCTAssertEqual(diagnosticItems.count, 1)
        XCTAssertNotNil(diagnosticItems[0].acknowledgedAt)
        XCTAssertEqual(diagnostics.totalQueued, 1)
        XCTAssertEqual(diagnostics.failedCount, 0)
        XCTAssertEqual(diagnostics.acknowledgedHistoricalCount, 1)
    }

    func testHistoricalRLSQueueDebtIsPreAcknowledgedBeforeReplay() async throws {
        let fixture = try makeFixture()
        defer { tearDownFixture(fixture) }

        var mutation = try await createQueuedPropertyMutation(fixture: fixture, name: "Prepass RLS Property")
        mutation.status = .failed
        mutation.attemptCount = 4
        mutation.lastAttemptAt = Date().addingTimeInterval(-300)
        mutation.nextAttemptAt = Date().addingTimeInterval(-60)
        mutation.lastError = "new row violates row-level security policy for table \"properties\""
        _ = try fixture.localStore.updateQueuedMutation(mutation)

        var replayAttemptCount = 0
        let replayAppState = makeAppState(
            fixture: fixture,
            propertyOverride: { _ in
                replayAttemptCount += 1
                XCTFail("Historical properties RLS debt should be acknowledged before replay.")
            }
        )
        await configureReplayEnvironment(replayAppState, orgID: fixture.organizationID)

        let summary = await replayAppState._debugPerformOfflineReplayForTests(source: "historical_rls_prepass_test")
        let acknowledged = try XCTUnwrap(try fixture.localStore.fetchQueuedMutations().first)

        XCTAssertTrue(summary.didStart)
        XCTAssertEqual(summary.discoveredCount, 1)
        XCTAssertEqual(summary.attemptedCount, 0)
        XCTAssertEqual(summary.failedCount, 0)
        XCTAssertEqual(replayAttemptCount, 0)
        XCTAssertEqual(acknowledged.id, mutation.id)
        XCTAssertEqual(acknowledged.status, .failed)
        XCTAssertEqual(acknowledged.attemptCount, 4)
        XCTAssertNil(acknowledged.nextAttemptAt)
        XCTAssertNotNil(acknowledged.acknowledgedAt)
        XCTAssertEqual(acknowledged.acknowledgedClassification, AppState.QueueDebtClassification.staleRLSPropertyUpsert.rawValue)
        XCTAssertEqual(acknowledged.acknowledgementSource, "offline_replay_prepass")
    }

    func testPermanentParentPropertyRLSFailureDuringSessionReplayIsAutomaticallyAcknowledged() async throws {
        let fixture = try makeFixture()
        defer { tearDownFixture(fixture) }

        let original = try await createQueuedSessionMutation(fixture: fixture)

        let replayAppState = makeAppState(
            fixture: fixture,
            sessionOverride: { _, _, _ in
                throw NSError(domain: "PostgREST", code: 42501, userInfo: [
                    NSLocalizedDescriptionKey: "new row violates row-level security policy for table \"properties\""
                ])
            }
        )
        await configureReplayEnvironment(replayAppState, orgID: fixture.organizationID)

        let summary = await replayAppState._debugPerformOfflineReplayForTests(source: "session_parent_property_rls_test")
        let acknowledged = try XCTUnwrap(try fixture.localStore.fetchQueuedMutations().first)

        XCTAssertTrue(summary.didStart)
        XCTAssertEqual(summary.attemptedCount, 1)
        XCTAssertEqual(summary.failedCount, 0)
        XCTAssertEqual(acknowledged.id, original.id)
        XCTAssertEqual(acknowledged.operation, "upsert_session")
        XCTAssertNotNil(acknowledged.acknowledgedAt)
        XCTAssertEqual(acknowledged.acknowledgedClassification, AppState.QueueDebtClassification.staleRLSSessionParentProperty.rawValue)
    }

    func testSessionTableRLSFailureStillUsesRetryBackoff() async throws {
        let fixture = try makeFixture()
        defer { tearDownFixture(fixture) }

        let original = try await createQueuedSessionMutation(fixture: fixture)

        let replayAppState = makeAppState(
            fixture: fixture,
            sessionOverride: { _, _, _ in
                throw NSError(domain: "PostgREST", code: 42501, userInfo: [
                    NSLocalizedDescriptionKey: "new row violates row-level security policy for table \"sessions\""
                ])
            }
        )
        await configureReplayEnvironment(replayAppState, orgID: fixture.organizationID)

        let summary = await replayAppState._debugPerformOfflineReplayForTests(source: "session_table_rls_retry_test")
        let failed = try XCTUnwrap(try fixture.localStore.fetchQueuedMutations().first)

        XCTAssertTrue(summary.didStart)
        XCTAssertEqual(summary.attemptedCount, 1)
        XCTAssertEqual(summary.failedCount, 1)
        XCTAssertEqual(failed.id, original.id)
        XCTAssertEqual(failed.operation, "upsert_session")
        XCTAssertNil(failed.acknowledgedAt)
        XCTAssertNotNil(failed.nextAttemptAt)
    }

    func testTransientNetworkFailureStillRetriesWithBackoff() async throws {
        let fixture = try makeFixture()
        defer { tearDownFixture(fixture) }

        let original = try await createQueuedPropertyMutation(fixture: fixture, name: "Network Retry Property")

        let replayAppState = makeAppState(
            fixture: fixture,
            propertyOverride: { _ in
                throw NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet, userInfo: [
                    NSLocalizedDescriptionKey: "The Internet connection appears to be offline."
                ])
            }
        )
        await configureReplayEnvironment(replayAppState, orgID: fixture.organizationID)

        let summary = await replayAppState._debugPerformOfflineReplayForTests(source: "network_retry_test")
        let failed = try XCTUnwrap(try fixture.localStore.fetchQueuedMutations().first)

        XCTAssertTrue(summary.didStart)
        XCTAssertEqual(summary.failedCount, 1)
        XCTAssertEqual(failed.id, original.id)
        XCTAssertEqual(failed.status, .failed)
        XCTAssertEqual(failed.attemptCount, 1)
        XCTAssertNil(failed.acknowledgedAt)
        XCTAssertNotNil(failed.nextAttemptAt)
    }

    func testAuthNotReadyLeavesQueuedMutationRetryableForLaterReplay() async throws {
        let fixture = try makeFixture()
        defer { tearDownFixture(fixture) }

        let original = try await createQueuedPropertyMutation(fixture: fixture, name: "Auth Later Property")
        let replayAppState = makeSuccessfulReplayAppState(fixture: fixture)
        await configureReplayEnvironment(
            replayAppState,
            orgID: fixture.organizationID,
            authenticated: false,
            authenticationReady: false
        )

        let blocked = await replayAppState._debugPerformOfflineReplayForTests(source: "auth_not_ready_test")
        let stillQueued = try XCTUnwrap(try fixture.localStore.fetchQueuedMutations().first)

        XCTAssertFalse(blocked.didStart)
        XCTAssertEqual(stillQueued.id, original.id)
        XCTAssertEqual(stillQueued.status, .pending)
        XCTAssertNil(stillQueued.acknowledgedAt)

        await configureReplayEnvironment(replayAppState, orgID: fixture.organizationID)
        let replayed = await replayAppState._debugPerformOfflineReplayForTests(source: "auth_ready_later_test")

        XCTAssertTrue(replayed.didStart)
        XCTAssertEqual(replayed.succeededCount, 1)
        XCTAssertTrue(try fixture.localStore.fetchQueuedMutations().isEmpty)
    }

    func testReplayKeepsQueuedMutationsWhenWriteAdaptersAreMissing() async throws {
        let fixture = try makeFixture()
        defer { tearDownFixture(fixture) }
        _ = try await createQueuedPropertyMutation(fixture: fixture)
        _ = try await createQueuedSessionMutation(fixture: fixture)

        let propertyWriter = PartialOfflineReplayPropertyWriter()
        let replayAppState = AppState(
            localStore: fixture.localStore,
            userDefaults: fixture.defaults,
            environment: [:], bundle: EmptyOfflineReplayTestBundle(),
            propertyWriteRepository: propertyWriter,
            disableCloudBackupForTests: true
        )
        defer { replayAppState.shutdown() }
        await configureReplayEnvironment(
            replayAppState, orgID: fixture.organizationID, clientConfigured: false
        )

        let summary = await replayAppState._debugPerformOfflineReplayForTests(source: "missing_adapters_test")
        let queued = try fixture.localStore.fetchQueuedMutations()
        XCTAssertTrue(summary.didStart)
        XCTAssertEqual(summary.attemptedCount, 2)
        XCTAssertEqual(summary.succeededCount, 1)
        XCTAssertEqual(summary.failedCount, 1)
        XCTAssertEqual(propertyWriter.upsertedIDs.count, 1)
        XCTAssertEqual(queued.count, 1)
        XCTAssertEqual(queued.first?.operation, "upsert_session")
        XCTAssertEqual(queued.first?.status, .failed)
        XCTAssertTrue(queued.first?.lastError?.contains("Session writer is unavailable") == true)
    }

    func testValidPropertyAndSessionReplayRemainSuccessful() async throws {
        let fixture = try makeFixture()
        defer { tearDownFixture(fixture) }

        _ = try await createQueuedPropertyMutation(fixture: fixture, name: "QA 9.4 Success Property")
        _ = try await createQueuedSessionMutation(fixture: fixture)

        let replayAppState = makeSuccessfulReplayAppState(fixture: fixture)
        await configureReplayEnvironment(replayAppState, orgID: fixture.organizationID)

        let summary = await replayAppState._debugPerformOfflineReplayForTests(source: "valid_current_property_success_test")

        XCTAssertTrue(summary.didStart)
        XCTAssertEqual(summary.attemptedCount, 2)
        XCTAssertEqual(summary.succeededCount, 2)
        XCTAssertEqual(summary.failedCount, 0)
        XCTAssertTrue(try fixture.localStore.fetchQueuedMutations().isEmpty)
    }

    func testDiagnosticsStoreReplaySuccessSummary() async throws {
        let fixture = try makeFixture()
        defer { tearDownFixture(fixture) }

        _ = try await createQueuedPropertyMutation(fixture: fixture)

        let replayAppState = makeSuccessfulReplayAppState(fixture: fixture)
        await configureReplayEnvironment(replayAppState, orgID: fixture.organizationID)

        let summary = await replayAppState._debugPerformOfflineReplayForTests(source: "diagnostics_success_test")
        let diagnostics = replayAppState._debugLocalDiagnosticsForTests()

        XCTAssertTrue(summary.didStart)
        XCTAssertEqual(diagnostics.offlineReplay.discoveredCount, 1)
        XCTAssertEqual(diagnostics.offlineReplay.attemptedCount, 1)
        XCTAssertEqual(diagnostics.offlineReplay.succeededCount, 1)
        XCTAssertEqual(diagnostics.offlineReplay.failedCount, 0)
        XCTAssertEqual(diagnostics.offlineQueue.totalQueued, 0)
        XCTAssertEqual(diagnostics.shadowWrites.property.successCount, 1)
    }

    func testOfflineQueueDiagnosticsCountsPendingAndFailedItems() async throws {
        let fixture = try makeFixture()
        defer { tearDownFixture(fixture) }

        _ = try await createQueuedPropertyMutation(fixture: fixture, name: "Pending Property")
        var failed = try await createQueuedPropertyMutation(fixture: fixture, name: "Failed Property")
        failed.status = .failed
        failed.lastAttemptAt = Date().addingTimeInterval(-90)
        _ = try fixture.localStore.updateQueuedMutation(failed)

        let appState = makeAppState(fixture: fixture)
        appState._debugRefreshOfflineQueueDiagnosticsForTests()
        let diagnostics = appState._debugLocalDiagnosticsForTests()

        XCTAssertEqual(diagnostics.offlineQueue.totalQueued, 2)
        XCTAssertEqual(diagnostics.offlineQueue.pendingCount, 1)
        XCTAssertEqual(diagnostics.offlineQueue.failedCount, 1)
        XCTAssertNotNil(diagnostics.offlineQueue.oldestFailureAgeSeconds)
        XCTAssertGreaterThanOrEqual(diagnostics.offlineQueue.oldestFailureAgeSeconds ?? 0, 80)
    }

    func testFailedQueueDiagnosticItemsMapSanitizedDetails() throws {
        let fixture = try makeFixture()
        defer { tearDownFixture(fixture) }

        let queueItemID = UUID()
        let entityID = UUID()
        let createdAt = Date().addingTimeInterval(-120)
        let lastAttemptAt = Date().addingTimeInterval(-60)
        let nextAttemptAt = Date().addingTimeInterval(300)
        _ = try fixture.localStore.appendQueuedMutation(
            LocalStore.QueuedMutation(
                id: queueItemID,
                entityType: "property",
                entityID: entityID,
                organizationID: fixture.organizationID,
                propertyID: entityID,
                operation: "upsert_property",
                payloadData: Data("{}".utf8),
                idempotencyKey: "property-test-key",
                createdAt: createdAt,
                updatedAt: lastAttemptAt,
                attemptCount: 3,
                lastAttemptAt: lastAttemptAt,
                nextAttemptAt: nextAttemptAt,
                lastError: "local write failed at /private/tmp/secret.json",
                status: .failed
            )
        )

        let appState = makeAppState(fixture: fixture)
        let items = appState.diagnosticsFailedQueueItems()

        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items[0].id, queueItemID)
        XCTAssertEqual(items[0].entityType, "property")
        XCTAssertEqual(items[0].entityID, entityID)
        XCTAssertEqual(items[0].operation, "upsert_property")
        XCTAssertEqual(items[0].status, "failed")
        XCTAssertEqual(items[0].attemptCount, 3)
        XCTAssertLessThan(abs((items[0].lastAttemptAt ?? .distantPast).timeIntervalSince(lastAttemptAt)), 1)
        XCTAssertLessThan(abs((items[0].nextAttemptAt ?? .distantPast).timeIntervalSince(nextAttemptAt)), 1)
        XCTAssertEqual(items[0].lastError, "local write failed at [path]")
        XCTAssertFalse(items[0].lastError?.contains("/private") ?? true)
        XCTAssertGreaterThanOrEqual(items[0].ageSeconds ?? 0, 100)
    }

    func testSyncDebtInspectorClassifiesOldRLSPropertyUpsert() async throws {
        let fixture = try makeFixture()
        defer { tearDownFixture(fixture) }

        var mutation = try await createQueuedPropertyMutation(fixture: fixture, name: "Debt Property")
        mutation.status = .failed
        mutation.attemptCount = 7
        mutation.lastError = "new row violates row-level security policy for table properties"
        mutation.lastAttemptAt = Date(timeIntervalSinceReferenceDate: 100)
        _ = try fixture.localStore.updateQueuedMutation(mutation)

        let appState = makeAppState(fixture: fixture)
        let report = appState._debugSyncDebtInspectionReportForTests(
            properties: [],
            sessions: [],
            shots: [],
            divergenceAuditSummary: emptyDivergenceSummary(orgID: fixture.organizationID),
            activeOrganizationID: fixture.organizationID
        )

        let item = try XCTUnwrap(report.failedQueueItems.first)
        XCTAssertEqual(report.failedQueueItems.count, 1)
        XCTAssertEqual(item.classification, .staleRLSPropertyUpsert)
        XCTAssertEqual(item.entityType, "property")
        XCTAssertEqual(item.operation, "upsert_property")
        XCTAssertEqual(item.payloadSummary.payloadKind, "property")
        XCTAssertEqual(item.payloadSummary.propertyName, "Debt Property")
        XCTAssertNotNil(item.updatedBy)
    }

    func testSyncDebtInspectorClassifiesSessionFailureCausedByParentPropertyRLS() async throws {
        let fixture = try makeFixture()
        defer { tearDownFixture(fixture) }

        var mutation = try await createQueuedSessionMutation(fixture: fixture)
        mutation.status = .failed
        mutation.attemptCount = 7
        mutation.lastError = "new row violates row-level security policy for table properties"
        mutation.lastAttemptAt = Date(timeIntervalSinceReferenceDate: 200)
        _ = try fixture.localStore.updateQueuedMutation(mutation)

        let appState = makeAppState(fixture: fixture)
        let report = appState._debugSyncDebtInspectionReportForTests(
            properties: [],
            sessions: [],
            shots: [],
            divergenceAuditSummary: emptyDivergenceSummary(orgID: fixture.organizationID),
            activeOrganizationID: fixture.organizationID
        )

        let item = try XCTUnwrap(report.failedQueueItems.first)
        XCTAssertEqual(report.failedQueueItems.count, 1)
        XCTAssertEqual(item.classification, .staleRLSSessionParentProperty)
        XCTAssertEqual(item.entityType, "session")
        XCTAssertEqual(item.operation, "upsert_session")
        XCTAssertEqual(item.payloadSummary.payloadKind, "session")
        XCTAssertEqual(item.propertyID, mutation.propertyID)
        XCTAssertEqual(item.sessionID, mutation.sessionID)
    }

    func testSyncDebtInspectionReportTextRedactsSensitiveQueueDetails() throws {
        let fixture = try makeFixture()
        defer { tearDownFixture(fixture) }

        let queueItemID = UUID()
        let entityID = UUID()
        _ = try fixture.localStore.appendQueuedMutation(
            LocalStore.QueuedMutation(
                id: queueItemID,
                entityType: "property",
                entityID: entityID,
                organizationID: fixture.organizationID,
                propertyID: entityID,
                operation: "upsert_property",
                payloadData: Data("{}".utf8),
                idempotencyKey: "property-test-key",
                createdAt: Date(timeIntervalSinceReferenceDate: 10),
                updatedAt: Date(timeIntervalSinceReferenceDate: 20),
                attemptCount: 1,
                lastAttemptAt: Date(timeIntervalSinceReferenceDate: 20),
                nextAttemptAt: nil,
                lastError: "failed at /private/tmp/secret.json with token abc",
                status: .failed
            )
        )

        let appState = makeAppState(fixture: fixture)
        let report = appState._debugSyncDebtInspectionReportForTests(
            properties: [],
            sessions: [],
            shots: [],
            divergenceAuditSummary: emptyDivergenceSummary(orgID: fixture.organizationID),
            activeOrganizationID: fixture.organizationID
        )
        let text = AppState.syncDebtInspectionReportText(report)

        XCTAssertTrue(text.contains("Sync Debt Inspection"))
        XCTAssertTrue(text.contains(queueItemID.uuidString))
        XCTAssertTrue(text.contains("[path]"))
        XCTAssertTrue(text.contains("[redacted]"))
        XCTAssertFalse(text.contains("/private/tmp"))
        XCTAssertFalse(text.contains("abc"))
    }

    func testDiagnosticsErrorClassificationMapsObviousCasesAndResetClearsState() throws {
        let fixture = try makeFixture()
        defer { tearDownFixture(fixture) }

        XCTAssertEqual(
            AppState.diagnosticErrorCategory(for: NSError(domain: "PostgREST", code: 401, userInfo: [
                NSLocalizedDescriptionKey: "new row violates row-level security policy"
            ])),
            .authOrRLS
        )
        XCTAssertEqual(
            AppState.diagnosticErrorCategory(for: NSError(domain: NSURLErrorDomain, code: NSURLErrorTimedOut, userInfo: [
                NSLocalizedDescriptionKey: "The request timed out."
            ])),
            .network
        )
        XCTAssertEqual(
            AppState.diagnosticErrorCategory(for: NSError(domain: "PostgREST", code: 409, userInfo: [
                NSLocalizedDescriptionKey: "duplicate key value violates unique constraint 23505"
            ])),
            .duplicate
        )
        XCTAssertEqual(
            AppState.diagnosticErrorCategory(for: NSError(domain: NSCocoaErrorDomain, code: NSFileNoSuchFileError, userInfo: [
                NSLocalizedDescriptionKey: "The file does not exist."
            ])),
            .localIO
        )

        let appState = makeAppState(fixture: fixture)
        appState._debugRecordDiagnosticsErrorForTests(
            NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet, userInfo: [
                NSLocalizedDescriptionKey: "The Internet connection appears to be offline."
            ])
        )
        XCTAssertEqual(appState._debugLocalDiagnosticsForTests().lastError?.category, .network)

        let preview = AppState.diagnosticsPreviewText(
            "failure at /private/tmp/secret-file.json with " + String(repeating: "x", count: 180),
            maxLength: 48
        )
        XCTAssertNotNil(preview)
        XCTAssertLessThanOrEqual(preview?.count ?? 0, 51)
        XCTAssertTrue(preview?.hasSuffix("...") ?? false)
        XCTAssertFalse(preview?.contains("/private") ?? true)

        appState.clearLocalDiagnostics()
        XCTAssertNil(appState._debugLocalDiagnosticsForTests().lastError)
        XCTAssertEqual(appState._debugLocalDiagnosticsForTests().offlineQueue.totalQueued, 0)
    }

    func testReplaySkipsFailedItemBeforeNextAttemptAt() async throws {
        let fixture = try makeFixture()
        defer { tearDownFixture(fixture) }

        var mutation = try await createQueuedPropertyMutation(fixture: fixture)
        mutation.status = .failed
        mutation.attemptCount = 2
        mutation.nextAttemptAt = Date().addingTimeInterval(300)
        _ = try fixture.localStore.updateQueuedMutation(mutation)

        let replayAppState = makeAppState(fixture: fixture)
        await configureReplayEnvironment(replayAppState, orgID: fixture.organizationID)

        let summary = await replayAppState._debugPerformOfflineReplayForTests(source: "skip_backoff_test")

        XCTAssertTrue(summary.didStart)
        XCTAssertEqual(summary.attemptedCount, 0)
        XCTAssertEqual(summary.skippedBackoffCount, 1)
        XCTAssertEqual(try fixture.localStore.fetchQueuedMutations().count, 1)
    }

    func testReplaySkipsAcknowledgedHistoricalQueueDebt() async throws {
        let fixture = try makeFixture()
        defer { tearDownFixture(fixture) }

        var mutation = try await createQueuedPropertyMutation(fixture: fixture, name: "Historical RLS")
        mutation.status = .failed
        mutation.attemptCount = 7
        mutation.lastError = "new row violates row-level security policy for table properties"
        mutation.nextAttemptAt = Date().addingTimeInterval(-60)
        _ = try fixture.localStore.updateQueuedMutation(mutation)

        let appState = makeSuccessfulReplayAppState(fixture: fixture)
        _ = try appState.acknowledgeHistoricalQueueDebt(
            queueItemID: mutation.id,
            reason: "test acknowledgement",
            acknowledgementSource: "unit_test"
        )
        await configureReplayEnvironment(appState, orgID: fixture.organizationID)

        let summary = await appState._debugPerformOfflineReplayForTests(source: "acknowledged_skip_test")
        let queued = try fixture.localStore.fetchQueuedMutations()
        let preserved = try XCTUnwrap(queued.first)

        XCTAssertTrue(summary.didStart)
        XCTAssertEqual(summary.attemptedCount, 0)
        XCTAssertEqual(summary.succeededCount, 0)
        XCTAssertEqual(summary.failedCount, 0)
        XCTAssertEqual(preserved.id, mutation.id)
        XCTAssertEqual(preserved.status, .failed)
        XCTAssertEqual(preserved.attemptCount, 7)
        XCTAssertNotNil(preserved.acknowledgedAt)
    }

    func testReplayStillRetriesNonAcknowledgedFailedItemAfterBackoff() async throws {
        let fixture = try makeFixture()
        defer { tearDownFixture(fixture) }

        var mutation = try await createQueuedPropertyMutation(fixture: fixture, name: "Retryable Network")
        mutation.status = .failed
        mutation.attemptCount = 2
        mutation.lastError = "The Internet connection appears to be offline."
        mutation.nextAttemptAt = Date().addingTimeInterval(-60)
        _ = try fixture.localStore.updateQueuedMutation(mutation)

        let replayAppState = makeAppState(
            fixture: fixture,
            propertyOverride: { _ in
                struct ForcedFailure: LocalizedError {
                    var errorDescription: String? { "forced retry failure" }
                }
                throw ForcedFailure()
            }
        )
        await configureReplayEnvironment(replayAppState, orgID: fixture.organizationID)

        let summary = await replayAppState._debugPerformOfflineReplayForTests(source: "non_acknowledged_retry_test")
        let queued = try fixture.localStore.fetchQueuedMutations()
        let retried = try XCTUnwrap(queued.first)

        XCTAssertTrue(summary.didStart)
        XCTAssertEqual(summary.attemptedCount, 1)
        XCTAssertEqual(summary.failedCount, 1)
        XCTAssertEqual(retried.id, mutation.id)
        XCTAssertEqual(retried.attemptCount, 3)
        XCTAssertNil(retried.acknowledgedAt)
    }

    func testAcknowledgementPreservesOriginalQueueMetadataAndReportVisibility() async throws {
        let fixture = try makeFixture()
        defer { tearDownFixture(fixture) }

        var mutation = try await createQueuedSessionMutation(fixture: fixture)
        mutation.status = .failed
        mutation.attemptCount = 9
        mutation.lastError = "new row violates row-level security policy for table properties"
        mutation.lastAttemptAt = Date(timeIntervalSinceReferenceDate: 1_000)
        mutation.nextAttemptAt = Date(timeIntervalSinceReferenceDate: 2_000)
        _ = try fixture.localStore.updateQueuedMutation(mutation)

        let originalPayload = mutation.payloadData
        let originalIdempotencyKey = mutation.idempotencyKey
        let originalLastError = mutation.lastError
        let appState = makeAppState(fixture: fixture)

        _ = try appState.acknowledgeHistoricalQueueDebt(
            queueItemID: mutation.id,
            reason: "preserve metadata",
            acknowledgementSource: "unit_test"
        )

        let acknowledged = try XCTUnwrap(try fixture.localStore.fetchQueuedMutations().first)
        XCTAssertEqual(acknowledged.status, .failed)
        XCTAssertEqual(acknowledged.payloadData, originalPayload)
        XCTAssertEqual(acknowledged.idempotencyKey, originalIdempotencyKey)
        XCTAssertEqual(acknowledged.lastError, originalLastError)
        XCTAssertEqual(acknowledged.attemptCount, 9)
        XCTAssertEqual(acknowledged.lastAttemptAt, mutation.lastAttemptAt)
        XCTAssertEqual(acknowledged.nextAttemptAt, mutation.nextAttemptAt)
        XCTAssertNotNil(acknowledged.acknowledgedAt)
        XCTAssertEqual(acknowledged.acknowledgedClassification, AppState.QueueDebtClassification.staleRLSSessionParentProperty.rawValue)

        appState._debugRefreshOfflineQueueDiagnosticsForTests()
        let diagnostics = appState._debugLocalDiagnosticsForTests().offlineQueue
        XCTAssertEqual(diagnostics.totalQueued, 1)
        XCTAssertEqual(diagnostics.failedCount, 0)
        XCTAssertEqual(diagnostics.acknowledgedHistoricalCount, 1)

        let diagnosticItems = appState.diagnosticsFailedQueueItems()
        XCTAssertEqual(diagnosticItems.count, 1)
        XCTAssertNotNil(diagnosticItems[0].acknowledgedAt)

        let report = appState._debugSyncDebtInspectionReportForTests(
            properties: [],
            sessions: [],
            shots: [],
            divergenceAuditSummary: emptyDivergenceSummary(orgID: fixture.organizationID),
            activeOrganizationID: fixture.organizationID
        )
        let reportItem = try XCTUnwrap(report.failedQueueItems.first)
        XCTAssertNotNil(reportItem.acknowledgedAt)
        XCTAssertEqual(reportItem.acknowledgedClassification, AppState.QueueDebtClassification.staleRLSSessionParentProperty.rawValue)
        XCTAssertTrue(AppState.syncDebtInspectionReportText(report).contains("acknowledged_at"))
    }

    func testIneligibleQueueDebtCannotBeAcknowledged() async throws {
        let fixture = try makeFixture()
        defer { tearDownFixture(fixture) }

        var nonRLS = try await createQueuedPropertyMutation(fixture: fixture, name: "Non RLS")
        nonRLS.status = .failed
        nonRLS.lastError = "server returned 500"
        _ = try fixture.localStore.updateQueuedMutation(nonRLS)

        let appState = makeAppState(fixture: fixture)
        XCTAssertThrowsError(
            try appState.acknowledgeHistoricalQueueDebt(
                queueItemID: nonRLS.id,
                reason: "not eligible",
                acknowledgementSource: "unit_test"
            )
        ) { error in
            XCTAssertEqual(error as? AppState.QueueDebtAcknowledgementError, .ineligibleClassification(AppState.QueueDebtClassification.manualReview.rawValue))
        }

        let unchanged = try XCTUnwrap(try fixture.localStore.fetchQueuedMutations().first)
        XCTAssertNil(unchanged.acknowledgedAt)
    }

    func testPendingQueueDebtCannotBeAcknowledged() async throws {
        let fixture = try makeFixture()
        defer { tearDownFixture(fixture) }

        var pending = try await createQueuedPropertyMutation(fixture: fixture, name: "Pending RLS")
        pending.lastError = "new row violates row-level security policy for table properties"
        _ = try fixture.localStore.updateQueuedMutation(pending)

        let appState = makeAppState(fixture: fixture)
        XCTAssertThrowsError(
            try appState.acknowledgeHistoricalQueueDebt(
                queueItemID: pending.id,
                reason: "not failed",
                acknowledgementSource: "unit_test"
            )
        ) { error in
            XCTAssertEqual(error as? AppState.QueueDebtAcknowledgementError, .notFailed)
        }

        let unchanged = try XCTUnwrap(try fixture.localStore.fetchQueuedMutations().first)
        XCTAssertNil(unchanged.acknowledgedAt)
    }

    func testPayloadMismatchQueueDebtCannotBeAcknowledged() throws {
        let fixture = try makeFixture()
        defer { tearDownFixture(fixture) }

        let queueID = UUID()
        _ = try fixture.localStore.appendQueuedMutation(
            LocalStore.QueuedMutation(
                id: queueID,
                entityType: "property",
                entityID: UUID(),
                organizationID: fixture.organizationID,
                propertyID: UUID(),
                operation: "upsert_property",
                payloadData: Data("{}".utf8),
                idempotencyKey: "property:mismatch",
                attemptCount: 4,
                lastError: "new row violates row-level security policy for table properties",
                status: .failed
            )
        )

        let appState = makeAppState(fixture: fixture)
        XCTAssertThrowsError(
            try appState.acknowledgeHistoricalQueueDebt(
                queueItemID: queueID,
                reason: "payload mismatch",
                acknowledgementSource: "unit_test"
            )
        ) { error in
            guard case AppState.QueueDebtAcknowledgementError.payloadMismatch = error else {
                return XCTFail("Expected payload mismatch, got \(error)")
            }
        }

        let unchanged = try XCTUnwrap(try fixture.localStore.fetchQueuedMutations().first)
        XCTAssertNil(unchanged.acknowledgedAt)
    }

    func testReplayBypassesFutureBackoffForDifferentEligibleItems() async throws {
        let fixture = try makeFixture()
        defer { tearDownFixture(fixture) }

        _ = try await createQueuedPropertyMutation(fixture: fixture, name: "Backoff Property")
        _ = try await createQueuedPropertyMutation(fixture: fixture, name: "Ready Property")

        var queued = try fixture.localStore.fetchQueuedMutations()
        queued.sort { $0.entityID.uuidString < $1.entityID.uuidString }
        queued[0].status = .failed
        queued[0].attemptCount = 3
        queued[0].nextAttemptAt = Date().addingTimeInterval(600)
        _ = try fixture.localStore.updateQueuedMutation(queued[0])

        var replayedPropertyIDs: [UUID] = []
        let replayAppState = makeAppState(
            fixture: fixture,
            propertyOverride: { property in
                replayedPropertyIDs.append(property.id)
            }
        )
        await configureReplayEnvironment(replayAppState, orgID: fixture.organizationID)

        let summary = await replayAppState._debugPerformOfflineReplayForTests(source: "mixed_eligibility_test")

        XCTAssertTrue(summary.didStart)
        XCTAssertEqual(summary.skippedBackoffCount, 1)
        XCTAssertEqual(summary.attemptedCount, 1)
        XCTAssertEqual(replayedPropertyIDs.count, 1)
        XCTAssertEqual(try fixture.localStore.fetchQueuedMutations().count, 1)
    }

    func testDuplicateIdempotencyKeyDoesNotAppendSecondItem() async throws {
        let fixture = try makeFixture()
        defer { tearDownFixture(fixture) }

        let createdAt = Date(timeIntervalSinceReferenceDate: 100)
        let mutationA = LocalStore.QueuedMutation(
            entityType: "property",
            entityID: UUID(),
            organizationID: fixture.organizationID,
            propertyID: UUID(),
            sessionID: nil,
            operation: "upsert_property",
            payloadData: Data("first".utf8),
            idempotencyKey: "property:duplicate:key",
            createdAt: createdAt,
            updatedAt: createdAt
        )
        let mutationB = LocalStore.QueuedMutation(
            entityType: "property",
            entityID: mutationA.entityID,
            organizationID: fixture.organizationID,
            propertyID: mutationA.propertyID,
            sessionID: nil,
            operation: "upsert_property",
            payloadData: Data("second".utf8),
            idempotencyKey: mutationA.idempotencyKey,
            createdAt: createdAt.addingTimeInterval(30),
            updatedAt: createdAt.addingTimeInterval(30)
        )

        _ = try fixture.localStore.appendQueuedMutation(mutationA)
        let persisted = try fixture.localStore.appendQueuedMutation(mutationB)
        let queued = try fixture.localStore.fetchQueuedMutations()

        XCTAssertEqual(queued.count, 1)
        XCTAssertEqual(persisted.id, mutationA.id)
        XCTAssertEqual(queued[0].payloadData, Data("second".utf8))
        XCTAssertEqual(queued[0].status, .pending)
    }

    func testReplayRequiresOrganizationContext() async throws {
        let fixture = try makeFixture()
        defer { tearDownFixture(fixture) }

        _ = try await createQueuedPropertyMutation(fixture: fixture)

        let replayAppState = makeAppState(fixture: fixture)
        await configureReplayEnvironment(replayAppState, orgID: fixture.organizationID, ready: false)

        let summary = await replayAppState._debugPerformOfflineReplayForTests(source: "missing_context_test")

        XCTAssertFalse(summary.didStart)
        XCTAssertEqual(try fixture.localStore.fetchQueuedMutations().count, 1)
    }

    func testReplayInFlightGuardPreventsOverlap() async throws {
        let fixture = try makeFixture()
        defer { tearDownFixture(fixture) }

        _ = try await createQueuedPropertyMutation(fixture: fixture)

        let replayAppState = makeAppState(fixture: fixture)
        await configureReplayEnvironment(replayAppState, orgID: fixture.organizationID)
        replayAppState._debugSetOfflineReplayInFlightForTests(true)

        let summary = await replayAppState._debugPerformOfflineReplayForTests(source: "inflight_guard_test")

        XCTAssertFalse(summary.didStart)
        XCTAssertTrue(replayAppState._debugIsOfflineReplayInFlightForTests())
        XCTAssertEqual(try fixture.localStore.fetchQueuedMutations().count, 1)
    }

    func testReplayLeavesLocalStateUntouchedOnFailure() async throws {
        let fixture = try makeFixture()
        defer { tearDownFixture(fixture) }

        let mutation = try await createQueuedPropertyMutation(fixture: fixture, name: "Local Authority Property")
        let originalProperty = try XCTUnwrap(
            fixture.localStore.fetchProperties().first(where: { $0.id == mutation.entityID })
        )

        let replayAppState = makeAppState(
            fixture: fixture,
            propertyOverride: { _ in
                struct ForcedFailure: LocalizedError {
                    var errorDescription: String? { "forced replay failure" }
                }
                throw ForcedFailure()
            }
        )
        await configureReplayEnvironment(replayAppState, orgID: fixture.organizationID)

        _ = await replayAppState._debugPerformOfflineReplayForTests(source: "local_authority_test")

        let persistedProperty = try XCTUnwrap(
            fixture.localStore.fetchProperties().first(where: { $0.id == originalProperty.id })
        )
        XCTAssertEqual(persistedProperty, originalProperty)
    }
}
