import Foundation
import XCTest
@testable import ScoutCapture

final class OfflinePropertyReplayMapperTests: XCTestCase {
    private let queuedID = UUID(uuidString: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")!
    private let queuedOrganizationID = UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!

    private func queueItem() -> OfflineQueuedMutation {
        OfflineQueuedMutation(
            entityType: "property",
            entityID: queuedID,
            organizationID: queuedOrganizationID,
            operation: "upsert_property",
            payloadData: Data(),
            idempotencyKey: "test",
            createdAt: Date(timeIntervalSinceReferenceDate: 100),
            updatedAt: Date(timeIntervalSinceReferenceDate: 200)
        )
    }

    private func payload() -> SupabasePropertyPayload {
        SupabasePropertyPayload(
            id: UUID(uuidString: "CCCCCCCC-CCCC-CCCC-CCCC-CCCCCCCCCCCC")!,
            orgID: UUID(uuidString: "DDDDDDDD-DDDD-DDDD-DDDD-DDDDDDDDDDDD")!,
            captureProfile: "residential",
            clientName: "Client",
            clientEmail: "client@example.com",
            clientPhone: "555-0100",
            name: "Queued property",
            addressLine1: "123 Main",
            city: "Columbus",
            state: "OH",
            postalCode: "43215",
            isArchived: true,
            updatedBy: UUID()
        )
    }

    func testCanonicalPayloadUsesQueueIdentityAndRetainsPropertyFields() {
        let result = OfflinePropertyReplayMapper.canonicalPayload(from: payload(), queueItem: queueItem()).property
        XCTAssertEqual(result.id, queuedID)
        XCTAssertEqual(result.orgID, queuedOrganizationID)
        XCTAssertEqual(result.name, "Queued property")
        XCTAssertEqual(result.clientEmail, "client@example.com")
        XCTAssertEqual(result.addressLine1, "123 Main")
        XCTAssertTrue(result.isArchived)
        XCTAssertNil(result.updatedBy)
    }

    func testHydratedPropertyPreservesQueueDatesAndExistingLocalFallbacks() {
        let result = OfflinePropertyReplayMapper.property(from: payload(), queueItem: queueItem())
        XCTAssertEqual(result.id, payload().id)
        XCTAssertEqual(result.orgId, queuedOrganizationID)
        XCTAssertEqual(result.name, "Queued property")
        XCTAssertEqual(result.street, "123 Main")
        XCTAssertEqual(result.zip, "43215")
        XCTAssertTrue(result.isArchived)
        XCTAssertNil(result.clientEmail)
        XCTAssertEqual(result.createdAt, Date(timeIntervalSinceReferenceDate: 100))
        XCTAssertEqual(result.updatedAt, Date(timeIntervalSinceReferenceDate: 200))
    }
}
