import XCTest
@testable import ScoutCapture

@MainActor
private final class FakePropertyStatusRepository: PropertyStatusRepository {
    let snapshot: PropertyStatusSnapshot
    private(set) var statusReadCount = 0
    private(set) var transitions: [(PropertyStatusTransition, UUID, UUID?, String)] = []

    init(snapshot: PropertyStatusSnapshot) { self.snapshot = snapshot }

    func rebuild(propertyID: UUID, reason: String) async throws -> PropertyStatusSnapshot { snapshot }
    func statuses(orgID: UUID, propertyIDs: [UUID]) async throws -> [PropertyStatusSnapshot] {
        statusReadCount += 1
        return orgID == snapshot.orgID && propertyIDs.contains(snapshot.propertyID) ? [snapshot] : []
    }
    func status(propertyID: UUID) async throws -> PropertyStatusSnapshot? {
        propertyID == snapshot.propertyID ? snapshot : nil
    }
    func upsertOccupancy(_ occupancy: PropertyOccupancyWrite) async throws { }
    func deleteOccupancy(orgID: UUID, propertyID: UUID) async throws { }
    func occupancy(orgID: UUID, propertyID: UUID) async throws -> PropertyOccupancySnapshot? { nil }
    func occupancies(orgID: UUID) async throws -> [PropertyOccupancySnapshot] { [] }
    func entryStatus(propertyID: UUID, sessionID: UUID?, deviceID: String) async throws -> PropertyEntrySnapshot? { nil }
    func releaseStaleLock(propertyID: UUID) async throws -> String { "already_unlocked" }
    func releaseLocalDraft(propertyID: UUID, sessionID: UUID, deviceID: String) async throws -> PropertyStatusSnapshot { snapshot }
    func transition(_ operation: PropertyStatusTransition, propertyID: UUID,
        sessionID: UUID?, deviceID: String, reason: String) async throws -> PropertyStatusSnapshot? {
        transitions.append((operation, propertyID, sessionID, deviceID))
        return operation == .pendingExport ? nil : snapshot
    }
}

@MainActor
final class PropertyStatusRepositoryTests: XCTestCase {
    func testInjectedStatusReadAndTransitionNeedNoSupabaseClient() async throws {
        let orgID = UUID()
        let propertyID = UUID()
        let sessionID = UUID()
        let snapshot = PropertyStatusSnapshot(propertyID: propertyID, orgID: orgID,
            status: .draft, activeSessionID: nil, draftSessionID: sessionID,
            pendingExportSessionID: nil, lastExportedSessionID: nil,
            ownerUserID: nil, ownerDeviceID: "test-device", heartbeatAt: nil,
            updatedAt: Date(), updatedBy: nil, statusReason: "draft_saved", revision: 1)
        let fake = FakePropertyStatusRepository(snapshot: snapshot)
        let suiteName = "PropertyStatusRepositoryTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: FileManager.default.temporaryDirectory
                .appendingPathComponent(suiteName)),
            userDefaults: defaults,
            environment: [:],
            propertyStatusRepository: fake,
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }
        app._debugSetOrganizationContextForTests(
            memberships: [ActiveOrganizationMembership(id: orgID, name: "Test",
                role: "owner")], activeOrganizationID: orgID, ready: true)

        let fetched = try await app.fetchPropertyStatusRecord(propertyID: propertyID)
        XCTAssertEqual(fetched, snapshot)
        XCTAssertEqual(fake.statusReadCount, 1)

        let wrote = await app._debugPerformPropertyStatusTransitionForTests(.pendingExport,
            propertyID: propertyID, sessionID: sessionID)
        XCTAssertTrue(wrote)
        XCTAssertEqual(fake.transitions.count, 1)
        XCTAssertEqual(fake.transitions.first?.0, .pendingExport)
        XCTAssertEqual(fake.transitions.first?.1, propertyID)
        XCTAssertEqual(fake.transitions.first?.2, sessionID)
    }
}
