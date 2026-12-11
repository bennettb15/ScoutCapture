import XCTest
@testable import ScoutCapture

private struct UnfilteredPropertyListRepository: PropertyListRepository {
    let records: [PropertyListRecord]
    func fetchProperties(organizationID: UUID) async throws -> [PropertyListRecord] { records }
}

@MainActor
private final class SequencedPropertyListRepository: PropertyListRepository {
    let responses: [[PropertyListRecord]]
    private var callCount = 0

    init(responses: [[PropertyListRecord]]) {
        self.responses = responses
    }

    func fetchProperties(organizationID: UUID) async throws -> [PropertyListRecord] {
        let index = min(callCount, responses.count - 1)
        callCount += 1
        return responses[index]
    }

    func numberOfFetches() -> Int { callCount }
}

@MainActor
final class PropertyListUseCaseTests: XCTestCase {
    private func record(organizationID: UUID, id: UUID = UUID()) -> PropertyListRecord {
        PropertyListRecord(
            id: id, orgID: organizationID, folderID: nil, captureProfile: nil,
            clientName: nil, clientEmail: nil, clientPhone: nil,
            name: "Test property", addressLine1: "123 Main St", city: "Columbus",
            state: "OH", postalCode: "43215", baselineSessionID: nil,
            isArchived: false, deletedAt: nil, createdAt: Date(timeIntervalSince1970: 1_700_000_000),
            updatedAt: Date(timeIntervalSince1970: 1_700_000_000), updatedBy: nil, revision: 1
        )
    }

    func testLoadsInjectedRepositoryAndKeepsOrganizationScope() async throws {
        let orgID = UUID()
        let property = record(organizationID: orgID)
        let useCase = PropertyListUseCase(repository: InMemoryPropertyListRepository(records: [property]))
        let loaded = try await useCase.load(
            organizationID: orgID, localCacheCount: 0, propertyScoped: false
        )
        XCTAssertEqual(loaded.map(\.id), [property.id])
    }

    func testInitialDisplayWaitsThroughTransientEmptyResponse() async throws {
        let orgID = UUID()
        let property = record(organizationID: orgID)
        let repository = SequencedPropertyListRepository(responses: [[], [property]])
        let useCase = PropertyListUseCase(repository: repository)

        let loaded = try await useCase.loadForInitialDisplay(
            organizationID: orgID,
            localCacheCount: 0,
            propertyScoped: false,
            emptyRetryDelaysNanoseconds: [0, 0, 0]
        )

        XCTAssertEqual(loaded.map(\.id), [property.id])
        let fetchCount = repository.numberOfFetches()
        XCTAssertEqual(fetchCount, 2)
    }

    func testInitialDisplayCanConfirmGenuinelyEmptyOrganization() async throws {
        let orgID = UUID()
        let repository = SequencedPropertyListRepository(responses: [[], [], []])
        let useCase = PropertyListUseCase(repository: repository)

        let loaded = try await useCase.loadForInitialDisplay(
            organizationID: orgID,
            localCacheCount: 0,
            propertyScoped: false,
            emptyRetryDelaysNanoseconds: [0, 0]
        )

        XCTAssertTrue(loaded.isEmpty)
        let fetchCount = repository.numberOfFetches()
        XCTAssertEqual(fetchCount, 3)
    }

    func testRejectsEmptyResponseThatWouldEraseExistingOrgList() async throws {
        let orgID = UUID()
        let useCase = PropertyListUseCase(repository: InMemoryPropertyListRepository(records: []))
        do {
            _ = try await useCase.load(organizationID: orgID, localCacheCount: 2, propertyScoped: false)
            XCTFail("Expected empty response rejection")
        } catch RemotePropertyFetchError.emptyResponseRejected(let count) {
            XCTAssertEqual(count, 2)
        }
        let scoped = try await useCase.load(
            organizationID: orgID, localCacheCount: 2, propertyScoped: true
        )
        XCTAssertTrue(scoped.isEmpty)
    }

    func testIncompleteLegacyAddressDoesNotHideOrganizationProperties() async throws {
        let orgID = UUID()
        let complete = record(organizationID: orgID)
        let legacy = PropertyListRecord(
            id: UUID(), orgID: orgID, folderID: nil, captureProfile: nil,
            clientName: nil, clientEmail: nil, clientPhone: nil,
            name: "Sample Property", addressLine1: "", city: "",
            state: "", postalCode: "", baselineSessionID: nil,
            isArchived: false, deletedAt: nil,
            createdAt: Date(timeIntervalSince1970: 1_700_000_000),
            updatedAt: Date(timeIntervalSince1970: 1_700_000_000),
            updatedBy: nil, revision: 1
        )
        let useCase = PropertyListUseCase(
            repository: InMemoryPropertyListRepository(records: [complete, legacy])
        )
        let loaded = try await useCase.load(
            organizationID: orgID, localCacheCount: 0, propertyScoped: false
        )
        XCTAssertEqual(Set(loaded.map(\.id)), Set([complete.id, legacy.id]))
    }

    func testRejectsCrossOrganizationRecord() async throws {
        let orgID = UUID()
        let property = record(organizationID: UUID())
        let useCase = PropertyListUseCase(repository: UnfilteredPropertyListRepository(records: [property]))
        do {
            _ = try await useCase.load(organizationID: orgID, localCacheCount: 0, propertyScoped: false)
            XCTFail("Expected scope rejection")
        } catch RemotePropertyFetchError.orgScopeMismatch(let expected, let actual, let propertyID) {
            XCTAssertEqual(expected, orgID)
            XCTAssertEqual(actual, property.orgID)
            XCTAssertEqual(propertyID, property.id)
        }
    }
}
