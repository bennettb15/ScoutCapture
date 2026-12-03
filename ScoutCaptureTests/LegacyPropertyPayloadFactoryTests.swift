import Foundation
import XCTest
@testable import ScoutCapture

final class LegacyPropertyPayloadFactoryTests: XCTestCase {
    private let propertyID = UUID()
    private let organizationID = UUID()

    private func metadata() -> SessionMetadata {
        SessionMetadata(
            schemaVersion: 12,
            propertyID: propertyID,
            sessionID: UUID(),
            propertyNameAtCapture: "Metadata property",
            propertyNameAtExport: nil,
            propertyStreetAtCapture: "  123 Main  ",
            propertyCityAtCapture: " Columbus ",
            propertyStateAtCapture: "OH",
            propertyZipAtCapture: "43215",
            startedAt: Date(),
            endedAt: nil,
            status: .draft,
            isBaselineSession: false,
            exportedAt: nil,
            appVersion: "test",
            deviceModel: "test",
            osVersion: "test",
            shots: [],
            issues: []
        )
    }

    func testPropertyFieldsTakePriorityAndKeepLegacyNormalization() {
        let userID = UUID()
        let property = Property(
            id: propertyID,
            orgId: organizationID,
            captureProfile: .residential,
            clientName: " Client ",
            clientPhone: " 555-0100 ",
            clientEmail: " client@example.com ",
            name: " Current property ",
            street: " 456 Broad ",
            city: " Lancaster ",
            state: " OH ",
            zip: " 43130 ",
            isArchived: true
        )
        let payload = LegacyPropertyPayloadFactory.make(
            propertyID: propertyID,
            organizationID: organizationID,
            property: property,
            metadata: metadata(),
            updatedBy: userID
        )
        XCTAssertEqual(payload.id, propertyID)
        XCTAssertEqual(payload.orgID, organizationID)
        XCTAssertEqual(payload.name, "Current property")
        XCTAssertEqual(payload.clientName, "Client")
        XCTAssertEqual(payload.clientEmail, "client@example.com")
        XCTAssertEqual(payload.addressLine1, "456 Broad")
        XCTAssertEqual(payload.city, "Lancaster")
        XCTAssertEqual(payload.captureProfile, "residential")
        XCTAssertTrue(payload.isArchived)
        XCTAssertEqual(payload.updatedBy, userID)
    }

    func testMetadataFallbackAndGeneratedNameRemainStable() {
        let fromMetadata = LegacyPropertyPayloadFactory.make(
            propertyID: propertyID,
            organizationID: organizationID,
            property: nil,
            metadata: metadata(),
            updatedBy: nil
        )
        XCTAssertEqual(fromMetadata.name, "Metadata property")
        XCTAssertEqual(fromMetadata.addressLine1, "123 Main")
        XCTAssertEqual(fromMetadata.city, "Columbus")
        XCTAssertFalse(fromMetadata.isArchived)

        let generated = LegacyPropertyPayloadFactory.make(
            propertyID: propertyID,
            organizationID: organizationID,
            property: nil,
            metadata: nil,
            updatedBy: nil
        )
        XCTAssertEqual(generated.name, "Property \(propertyID.uuidString)")
        XCTAssertNil(generated.addressLine1)
    }
}
