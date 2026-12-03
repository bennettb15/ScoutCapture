import Foundation
import XCTest
@testable import ScoutCapture

final class OfflineMutationFactoryTests: XCTestCase {
    private let organizationID = UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!
    private let propertyID = UUID(uuidString: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")!
    private let sessionID = UUID(uuidString: "CCCCCCCC-CCCC-CCCC-CCCC-CCCCCCCCCCCC")!

    func testPropertyEnvelopeRetainsLegacyPayloadAndRetryKey() throws {
        let legacy = Data("""
        {"property":{"id":"bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb","org_id":"aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa","name":"Queue test"}}
        """.utf8)
        let payload = try JSONDecoder().decode(QueuedPropertyMutationPayload.self, from: legacy)
        let mutation = try OfflineMutationFactory.property(
            propertyID: propertyID,
            organizationID: organizationID,
            updatedAt: Date(timeIntervalSinceReferenceDate: 123.5),
            payload: payload
        )

        XCTAssertEqual(mutation.entityType, "property")
        XCTAssertEqual(mutation.operation, "upsert_property")
        XCTAssertEqual(mutation.entityID, propertyID)
        XCTAssertEqual(mutation.organizationID, organizationID)
        XCTAssertEqual(mutation.propertyID, propertyID)
        XCTAssertNil(mutation.sessionID)
        XCTAssertEqual(mutation.idempotencyKey,
                       "property:aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa:bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb:123.5")
        let decoded = try JSONDecoder().decode(QueuedPropertyMutationPayload.self, from: mutation.payloadData)
        XCTAssertEqual(decoded.property.name, "Queue test")
        XCTAssertFalse(decoded.property.isArchived)
    }

    func testSessionEnvelopeRetainsLegacyPayloadAndRetryKey() throws {
        let legacy = Data("""
        {"property":{"id":"bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb","org_id":"aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa","name":"Queue test"},"session":{"id":"cccccccc-cccc-cccc-cccc-cccccccccccc","org_id":"aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa","property_id":"bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb","status":"draft","started_at":"2026-12-03T00:00:00Z"}}
        """.utf8)
        let payload = try JSONDecoder().decode(QueuedSessionMutationPayload.self, from: legacy)
        let mutation = try OfflineMutationFactory.session(
            sessionID: sessionID,
            propertyID: propertyID,
            organizationID: organizationID,
            startedAt: Date(timeIntervalSinceReferenceDate: 456.25),
            status: "draft",
            shadowWriteTimestamp: Date(timeIntervalSinceReferenceDate: 789.75),
            payload: payload
        )

        XCTAssertEqual(mutation.entityType, "session")
        XCTAssertEqual(mutation.operation, "upsert_session")
        XCTAssertEqual(mutation.entityID, sessionID)
        XCTAssertEqual(mutation.propertyID, propertyID)
        XCTAssertEqual(mutation.sessionID, sessionID)
        XCTAssertEqual(mutation.idempotencyKey,
                       "session:aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa:cccccccc-cccc-cccc-cccc-cccccccccccc:456.25:draft:789.75")
        let decoded = try JSONDecoder().decode(QueuedSessionMutationPayload.self, from: mutation.payloadData)
        XCTAssertEqual(decoded.session.status, "draft")
        XCTAssertEqual(decoded.session.propertyID, propertyID)
    }
}
