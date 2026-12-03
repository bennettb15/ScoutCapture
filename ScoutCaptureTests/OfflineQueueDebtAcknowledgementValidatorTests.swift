import Foundation
import XCTest
@testable import ScoutCapture

final class OfflineQueueDebtAcknowledgementValidatorTests: XCTestCase {
    private let organizationID = UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!
    private let propertyID = UUID(uuidString: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")!
    private let sessionID = UUID(uuidString: "CCCCCCCC-CCCC-CCCC-CCCC-CCCCCCCCCCCC")!

    private func item(operation: String, json: String) -> OfflineQueuedMutation {
        var result = OfflineQueuedMutation(
            entityType: operation == "upsert_session" ? "session" : "property",
            entityID: operation == "upsert_session" ? sessionID : propertyID,
            organizationID: organizationID,
            propertyID: propertyID,
            sessionID: operation == "upsert_session" ? sessionID : nil,
            operation: operation,
            payloadData: Data(json.utf8),
            idempotencyKey: "test",
            status: .failed
        )
        result.lastError = "row-level security on properties"
        return result
    }

    private func validate(
        _ item: OfflineQueuedMutation,
        classification: OfflineQueueDebtClassification
    ) throws {
        let summary = OfflineMutationPayloadInspector.summary(for: item, sanitizeError: { _ in "redacted" })
        try OfflineQueueDebtAcknowledgementValidator.validate(
            item: item, classification: classification,
            payloadSummary: summary, sanitizeError: { _ in "redacted" }
        )
    }

    func testMatchingPropertyAndSessionPayloadsAreEligible() throws {
        let property = item(operation: "upsert_property", json: """
        {"property":{"id":"bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb","org_id":"aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa","name":"Test"}}
        """)
        try validate(property, classification: .staleRLSPropertyUpsert)

        let session = item(operation: "upsert_session", json: """
        {"property":{"id":"bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb","org_id":"aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa","name":"Test"},"session":{"id":"cccccccc-cccc-cccc-cccc-cccccccccccc","org_id":"aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa","property_id":"bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb","status":"draft","started_at":"2026-12-03T00:00:00Z"}}
        """)
        try validate(session, classification: .staleRLSSessionParentProperty)
    }

    func testWrongPayloadIdentityIsRejected() {
        var property = item(operation: "upsert_property", json: """
        {"property":{"id":"bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb","org_id":"aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa","name":"Test"}}
        """)
        property.entityID = UUID()
        XCTAssertThrowsError(try validate(property, classification: .staleRLSPropertyUpsert)) { error in
            XCTAssertEqual(error as? OfflineQueueDebtAcknowledgementError,
                           .payloadMismatch("property payload ID does not match queue entity ID"))
        }
    }

    func testPendingItemCannotBeAcknowledged() {
        var property = item(operation: "upsert_property", json: """
        {"property":{"id":"bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb","org_id":"aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa","name":"Test"}}
        """)
        property.status = .pending
        XCTAssertThrowsError(try validate(property, classification: .staleRLSPropertyUpsert)) { error in
            XCTAssertEqual(error as? OfflineQueueDebtAcknowledgementError, .notFailed)
        }
    }

    func testMalformedPayloadCannotBeAcknowledged() {
        let property = item(operation: "upsert_property", json: "not json")
        XCTAssertThrowsError(try validate(property, classification: .staleRLSPropertyUpsert)) { error in
            XCTAssertEqual(error as? OfflineQueueDebtAcknowledgementError, .payloadMismatch("redacted"))
        }
    }
}
