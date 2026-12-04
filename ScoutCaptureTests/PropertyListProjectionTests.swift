import XCTest
@testable import ScoutCapture

final class PropertyListProjectionTests: XCTestCase {
    private func record(id: UUID, orgID: UUID, name: String, createdAt: Date?) -> PropertyListRecord {
        PropertyListRecord(
            id: id, orgID: orgID, folderID: " 00001 ", captureProfile: nil,
            clientName: " Test ", clientEmail: nil, clientPhone: nil,
            name: name, addressLine1: " 123 Main St ", city: " Columbus ",
            state: " OH ", postalCode: " 43215 ", baselineSessionID: nil,
            isArchived: false, deletedAt: nil, createdAt: createdAt,
            updatedAt: Date(timeIntervalSince1970: 1_700_000_000),
            updatedBy: nil, revision: 1
        )
    }

    func testProjectionShowsLegacyPropertyWithoutAddress() throws {
        let orgID = UUID()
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
        let projection = PropertyListProjection(allProperties: [], visibleProperties: [])
        let result = try projection.project(
            validatedRecords: [legacy], requestedOrganizationID: orgID
        )
        XCTAssertEqual(result.properties.map(\.id), [legacy.id])
        XCTAssertEqual(result.properties.first?.address, "")
    }

    func testProjectionUsesLocalCreatedDateAndHasStableFingerprintAcrossInputOrder() throws {
        let orgID = UUID()
        let firstID = UUID(), secondID = UUID()
        let firstDate = Date(timeIntervalSince1970: 1_600_000_000)
        let secondDate = Date(timeIntervalSince1970: 1_650_000_000)
        let local = Property(id: firstID, orgId: orgID, captureProfile: .commercial,
                             name: "Original", createdAt: firstDate)
        let projection = PropertyListProjection(allProperties: [local], visibleProperties: [])
        let first = record(id: firstID, orgID: orgID, name: "First", createdAt: nil)
        let second = record(id: secondID, orgID: orgID, name: "Second", createdAt: secondDate)

        let forward = try projection.project(
            validatedRecords: [first, second], requestedOrganizationID: orgID
        )
        let reversed = try projection.project(
            validatedRecords: [second, first], requestedOrganizationID: orgID
        )

        XCTAssertEqual(forward.properties.map(\.id), [firstID, secondID])
        XCTAssertEqual(forward.properties.first?.createdAt, firstDate)
        XCTAssertEqual(forward.properties.first?.captureProfile, .commercial)
        XCTAssertEqual(forward.properties.first?.address, "123 Main St, Columbus, OH 43215")
        XCTAssertEqual(forward.properties, reversed.properties)
        XCTAssertEqual(forward.fingerprint, reversed.fingerprint)
    }
}
