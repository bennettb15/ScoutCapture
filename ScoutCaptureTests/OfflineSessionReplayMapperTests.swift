import Foundation
import XCTest
@testable import ScoutCapture

final class OfflineSessionReplayMapperTests: XCTestCase {
    private let organizationID = UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!
    private let propertyID = UUID(uuidString: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")!
    private let sessionID = UUID(uuidString: "CCCCCCCC-CCCC-CCCC-CCCC-CCCCCCCCCCCC")!

    private func payload(status: String = "completed") throws -> QueuedSessionMutationPayload {
        let json = """
        {"property":{"id":"bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb","org_id":"aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa","name":"Replay property"},"session":{"id":"cccccccc-cccc-cccc-cccc-cccccccccccc","org_id":"aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa","property_id":"bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb","status":"\(status)","started_at":"2026-12-03T00:00:00Z"}}
        """
        return try JSONDecoder().decode(QueuedSessionMutationPayload.self, from: Data(json.utf8))
    }

    private func queueItem() -> OfflineQueuedMutation {
        OfflineQueuedMutation(
            entityType: "session",
            entityID: sessionID,
            organizationID: organizationID,
            propertyID: propertyID,
            sessionID: sessionID,
            operation: "upsert_session",
            payloadData: Data(),
            idempotencyKey: "test"
        )
    }

    func testCompletedSessionAndMetadataKeepLegacyReplayFields() throws {
        let payload = try payload()
        let startedAt = Date(timeIntervalSinceReferenceDate: 100)
        let completedAt = Date(timeIntervalSinceReferenceDate: 200)
        let session = OfflineSessionReplayMapper.session(
            from: payload,
            queueItem: queueItem(),
            startedAt: startedAt,
            completedAt: completedAt,
            fallbackNow: Date(timeIntervalSinceReferenceDate: 300)
        )
        XCTAssertEqual(session.id, sessionID)
        XCTAssertEqual(session.propertyID, propertyID)
        XCTAssertEqual(session.startedAt, startedAt)
        XCTAssertEqual(session.endedAt, completedAt)
        XCTAssertEqual(session.status, .completed)
        XCTAssertTrue(session.isSealed)
        XCTAssertNil(session.exportedAt)

        let metadata = OfflineSessionReplayMapper.metadata(from: payload, session: session)
        XCTAssertEqual(metadata.schemaVersion, 12)
        XCTAssertEqual(metadata.propertyID, propertyID)
        XCTAssertEqual(metadata.sessionID, sessionID)
        XCTAssertEqual(metadata.orgID, organizationID)
        XCTAssertEqual(metadata.propertyNameAtCapture, "Replay property")
        XCTAssertEqual(metadata.status, .completed)
        XCTAssertTrue(metadata.isSealed)
        XCTAssertEqual(metadata.appVersion, "offline-replay")
        XCTAssertTrue(metadata.shots.isEmpty)
        XCTAssertTrue(metadata.issues.isEmpty)
    }

    func testUnknownStatusAndMissingStartDateUseDraftAndFallbackTime() throws {
        let payload = try payload(status: "unknown")
        let fallback = Date(timeIntervalSinceReferenceDate: 300)
        let session = OfflineSessionReplayMapper.session(
            from: payload,
            queueItem: queueItem(),
            startedAt: nil,
            completedAt: nil,
            fallbackNow: fallback
        )
        XCTAssertEqual(session.status, .draft)
        XCTAssertEqual(session.startedAt, fallback)
        XCTAssertNil(session.endedAt)
        XCTAssertFalse(session.isSealed)
    }
}
