import XCTest
@testable import ScoutCapture

private final class SkipDeltaPlanner: PropertyDeltaPlanning {
    private(set) var calls = 0
    func plan(record: RemotePropertyDeltaRecord, existing: Property?) -> PropertyDeltaDecision {
        calls += 1
        return .skip(localNewer: false)
    }
}

@MainActor
final class PropertyDeltaPlannerTests: XCTestCase {
    private let oldDate = Date(timeIntervalSince1970: 1_600_000_000)
    private let newDate = Date(timeIntervalSince1970: 1_700_000_000)

    private func record(
        id: UUID = UUID(), orgID: UUID, updatedAt: Date,
        captureProfile: String? = nil, isArchived: Bool = false, deletedAt: Date? = nil
    ) -> RemotePropertyDeltaRecord {
        RemotePropertyDeltaRecord(
            id: id, orgID: orgID, folderID: " 00001 ", captureProfile: captureProfile,
            clientName: " Client ", clientEmail: nil, clientPhone: nil,
            name: " Remote ", addressLine1: " 123 Main St ", city: " Columbus ",
            state: " OH ", postalCode: " 43215 ", baselineSessionID: nil,
            isArchived: isArchived, createdAt: oldDate, updatedAt: updatedAt,
            updatedBy: nil, revision: 1, deletedAt: deletedAt
        )
    }

    func testLocalNewerPropertyIsSkipped() {
        let id = UUID(), orgID = UUID()
        let existing = Property(id: id, orgId: orgID, name: "Local", createdAt: oldDate, updatedAt: newDate)
        switch PropertyDeltaPlanner().plan(record: record(id: id, orgID: orgID, updatedAt: oldDate), existing: existing) {
        case let .skip(localNewer): XCTAssertTrue(localNewer)
        default: XCTFail("Expected skip")
        }
    }

    func testStaleOrganizationIsCorrectedWithoutOverwritingLocalProperty() {
        let id = UUID(), orgID = UUID()
        let existing = Property(id: id, orgId: UUID(), name: "Keep local", createdAt: oldDate, updatedAt: newDate)
        switch PropertyDeltaPlanner().plan(record: record(id: id, orgID: orgID, updatedAt: oldDate), existing: existing) {
        case let .correctOrganization(corrected):
            XCTAssertEqual(corrected.orgId, orgID)
            XCTAssertEqual(corrected.name, "Keep local")
            XCTAssertEqual(corrected.updatedAt, newDate)
        default: XCTFail("Expected organization correction")
        }
    }

    func testNewerRemotePreservesLocalCreatedDateAndCaptureProfile() {
        let id = UUID(), orgID = UUID()
        let existing = Property(id: id, orgId: orgID, captureProfile: .commercial,
                                name: "Local", createdAt: oldDate, updatedAt: oldDate)
        switch PropertyDeltaPlanner().plan(record: record(id: id, orgID: orgID, updatedAt: newDate), existing: existing) {
        case let .upsert(candidate):
            XCTAssertEqual(candidate.createdAt, oldDate)
            XCTAssertEqual(candidate.captureProfile, .commercial)
            XCTAssertEqual(candidate.address, "123 Main St, Columbus, OH, 43215")
            XCTAssertEqual(candidate.updatedAt, newDate)
        default: XCTFail("Expected upsert")
        }
    }

    func testAppStateAcceptsReplacementPlannerWithoutBackend() throws {
        let orgID = UUID(), id = UUID()
        let fake = SkipDeltaPlanner()
        let suite = "PropertyDeltaPlannerTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        let app = AppState(localStore: LocalStore(testStorageRootURL: root), userDefaults: defaults,
                           environment: [:], propertyDeltaPlanner: fake, disableCloudBackupForTests: true)
        defer { app.shutdown() }
        let delta = AppState.DebugRemotePropertyDeltaInput(
            id: id, orgID: orgID, folderID: nil, clientName: nil,
            clientEmail: nil, clientPhone: nil, name: "Test",
            addressLine1: "123 Main St", city: "Columbus", state: "OH", postalCode: "43215",
            baselineSessionID: nil, isArchived: false, createdAt: oldDate,
            updatedAt: newDate, deletedAt: nil
        )
        let result = app._debugApplySyncDeltaPropertiesForTests(records: [delta], orgID: orgID)
        XCTAssertEqual(result.applied, 0)
        XCTAssertEqual(result.skipped, 1)
        XCTAssertEqual(fake.calls, 1)
        XCTAssertTrue(app._debugAllPropertiesForTests().isEmpty)
    }
}
