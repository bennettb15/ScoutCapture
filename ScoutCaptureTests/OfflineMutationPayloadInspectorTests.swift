import Foundation
import XCTest
@testable import ScoutCapture

final class OfflineMutationPayloadInspectorTests: XCTestCase {
    private let organizationID = UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!
    private let propertyID = UUID(uuidString: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")!
    private let sessionID = UUID(uuidString: "CCCCCCCC-CCCC-CCCC-CCCC-CCCCCCCCCCCC")!
    private let actorID = UUID(uuidString: "DDDDDDDD-DDDD-DDDD-DDDD-DDDDDDDDDDDD")!

    private func mutation(operation: String, json: String) -> OfflineQueuedMutation {
        OfflineQueuedMutation(
            entityType: "test",
            entityID: propertyID,
            organizationID: organizationID,
            operation: operation,
            payloadData: Data(json.utf8),
            idempotencyKey: "test"
        )
    }

    func testPropertySummaryReadsLegacyIdentityAndTrimsName() {
        let item = mutation(operation: "upsert_property", json: """
        {"property":{"id":"bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb","org_id":"aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa","name":"  Queue property  ","updated_by":"dddddddd-dddd-dddd-dddd-dddddddddddd"}}
        """)
        let result = OfflineMutationPayloadInspector.summary(for: item, sanitizeError: { _ in "redacted" })
        XCTAssertEqual(result.payloadKind, "property")
        XCTAssertEqual(result.payloadOrgID, organizationID)
        XCTAssertEqual(result.payloadPropertyID, propertyID)
        XCTAssertNil(result.payloadSessionID)
        XCTAssertEqual(result.propertyName, "Queue property")
        XCTAssertEqual(result.updatedBy, actorID)
        XCTAssertNil(result.decodeError)
    }

    func testSessionSummaryReadsLegacyStatusAndPropertyActorFallback() {
        let item = mutation(operation: "upsert_session", json: """
        {"property":{"id":"bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb","org_id":"aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa","name":"Queue property","updated_by":"dddddddd-dddd-dddd-dddd-dddddddddddd"},"session":{"id":"cccccccc-cccc-cccc-cccc-cccccccccccc","org_id":"aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa","property_id":"bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb","status":"draft","started_at":"2026-12-03T00:00:00Z"}}
        """)
        let result = OfflineMutationPayloadInspector.summary(for: item, sanitizeError: { _ in "redacted" })
        XCTAssertEqual(result.payloadKind, "session")
        XCTAssertEqual(result.payloadSessionID, sessionID)
        XCTAssertEqual(result.payloadPropertyID, propertyID)
        XCTAssertEqual(result.sessionStatus, "draft")
        XCTAssertEqual(result.sessionStartedAt, "2026-12-03T00:00:00Z")
        XCTAssertEqual(result.updatedBy, actorID)
    }

    func testMalformedPayloadUsesCallerSanitizer() {
        let item = mutation(operation: "upsert_session", json: "not json")
        let result = OfflineMutationPayloadInspector.summary(for: item, sanitizeError: { _ in "redacted" })
        XCTAssertEqual(result.payloadKind, "session")
        XCTAssertEqual(result.decodeError, "redacted")
        XCTAssertNil(result.payloadSessionID)
    }

    func testUnsupportedOperationStaysVisible() {
        let item = mutation(operation: "unknown", json: "{}")
        let result = OfflineMutationPayloadInspector.summary(for: item, sanitizeError: { _ in "redacted" })
        XCTAssertEqual(result.payloadKind, "unsupported")
        XCTAssertEqual(result.decodeError, "Unsupported queued operation: unknown")
    }
}
