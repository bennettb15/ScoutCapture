import XCTest
@testable import ScoutCapture

private final class FakePropertyDeltaSyncStore: PropertyDeltaLocalRepository {
    private(set) var created: [Property] = []
    private(set) var replacementCount = 0

    func create(_ property: Property) throws -> Property {
        created.append(property)
        return property
    }
    func update(_ property: Property) throws -> Property { property }
    func organizations() throws -> [Organization] { [] }
    func replaceCache(properties: [Property], organizations: [Organization]) throws {
        replacementCount += 1
    }
}

final class PropertyDeltaSyncUseCaseTests: XCTestCase {
    private func record(id: UUID, orgID: UUID, updatedAt: Date) -> RemotePropertyDeltaRecord {
        RemotePropertyDeltaRecord(
            id: id, orgID: orgID, folderID: nil, captureProfile: nil,
            clientName: nil, clientEmail: nil, clientPhone: nil,
            name: "Remote", addressLine1: "123 Main St", city: "Columbus",
            state: "OH", postalCode: "43215", baselineSessionID: nil,
            isArchived: false, createdAt: Date(timeIntervalSince1970: 1_600_000_000),
            updatedAt: updatedAt, updatedBy: nil, revision: 1, deletedAt: nil
        )
    }

    func testUseCaseAppliesRemotePropertyWithoutAppStateOrBackend() {
        let id = UUID(), orgID = UUID()
        let store = FakePropertyDeltaSyncStore()
        let useCase = PropertyDeltaSyncUseCase(planner: PropertyDeltaPlanner(), repository: store)
        let result = useCase.apply(
            records: [record(id: id, orgID: orgID, updatedAt: Date(timeIntervalSince1970: 1_700_000_000))],
            organizationID: orgID, currentProperties: [], currentOrganizations: []
        )
        XCTAssertEqual(result.applied, 1)
        XCTAssertEqual(result.skipped, 0)
        XCTAssertTrue(result.didMutate)
        XCTAssertEqual(result.properties.map(\.id), [id])
        XCTAssertEqual(store.created.map(\.id), [id])
        XCTAssertEqual(store.replacementCount, 1)
    }

    func testSkippedDeltaDoesNotRewriteCache() {
        let id = UUID(), orgID = UUID()
        let local = Property(id: id, orgId: orgID, name: "Local",
                             createdAt: Date(timeIntervalSince1970: 1_600_000_000),
                             updatedAt: Date(timeIntervalSince1970: 1_800_000_000))
        let store = FakePropertyDeltaSyncStore()
        let result = PropertyDeltaSyncUseCase(planner: PropertyDeltaPlanner(), repository: store).apply(
            records: [record(id: id, orgID: orgID, updatedAt: Date(timeIntervalSince1970: 1_700_000_000))],
            organizationID: orgID, currentProperties: [local], currentOrganizations: []
        )
        XCTAssertEqual(result.applied, 0)
        XCTAssertEqual(result.skipped, 1)
        XCTAssertFalse(result.didMutate)
        XCTAssertEqual(result.properties, [local])
        XCTAssertTrue(store.created.isEmpty)
        XCTAssertEqual(store.replacementCount, 0)
    }
}
