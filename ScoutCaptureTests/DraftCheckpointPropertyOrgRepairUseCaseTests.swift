import Foundation
import XCTest
@testable import ScoutCapture

final class DraftCheckpointPropertyOrgRepairUseCaseTests: XCTestCase {
    private struct Cache: PropertyCacheStoring {
        let properties: [Property]
        func fetchProperties() throws -> [Property] { properties }
        func fetchOrganizations() throws -> [Organization] { [] }
        func fetchHubIndex(downloadTimeout: TimeInterval) throws -> PropertyCacheSnapshot? { nil }
        func fetchLocalHubIndex() throws -> PropertyCacheSnapshot? { nil }
        func replace(properties: [Property], organizations: [Organization]) throws {}
        func fingerprint() -> String { "" }
    }

    private final class Writer: PropertyCatalogWriting {
        var repaired: (propertyID: UUID, orgID: UUID, name: String)?
        func createProperty(_ property: Property) throws -> Property { property }
        func updateProperty(_ property: Property) throws -> Property { property }
        func deleteProperty(id: UUID) throws {}
        func repairPropertyOrgIDForSessionSnapshotValidation(
            propertyID: UUID, canonicalOrgID: UUID, organizationName: String
        ) throws -> Property {
            repaired = (propertyID, canonicalOrgID, organizationName)
            return Property(id: propertyID, orgId: canonicalOrgID, name: "Repaired")
        }
    }

    func testRepairsOnlyMismatchedSavedPropertyOrganization() throws {
        let canonicalID = UUID()
        let property = Property(orgId: UUID(), name: "Test")
        let writer = Writer()
        let repaired = try DraftCheckpointPropertyOrgRepairUseCase(
            propertyCacheStore: Cache(properties: [property]),
            propertyCatalogWriter: writer
        ).repairIfNeeded(
            propertyID: property.id,
            canonicalOrganizationID: canonicalID,
            organizationName: "Scout Dev 2 Test"
        )
        XCTAssertTrue(repaired)
        XCTAssertEqual(writer.repaired?.propertyID, property.id)
        XCTAssertEqual(writer.repaired?.orgID, canonicalID)
        XCTAssertEqual(writer.repaired?.name, "Scout Dev 2 Test")
    }

    func testMatchingOrMissingPropertyDoesNotWrite() throws {
        let canonicalID = UUID()
        let property = Property(orgId: canonicalID, name: "Test")
        let writer = Writer()
        let useCase = DraftCheckpointPropertyOrgRepairUseCase(
            propertyCacheStore: Cache(properties: [property]),
            propertyCatalogWriter: writer
        )
        XCTAssertFalse(try useCase.repairIfNeeded(
            propertyID: property.id,
            canonicalOrganizationID: canonicalID,
            organizationName: "Test Org"
        ))
        XCTAssertFalse(try useCase.repairIfNeeded(
            propertyID: UUID(),
            canonicalOrganizationID: canonicalID,
            organizationName: "Test Org"
        ))
        XCTAssertNil(writer.repaired)
    }
}
