import XCTest
@testable import ScoutCapture

final class IssueHistoryProjectorTests: XCTestCase {
    private let projector: any IssueHistoryProjecting = IssueHistoryProjector()

    func testHistoryShowsCreatedAndFollowUpWithCurrentDetails() {
        let firstShotID = UUID(), followUpShotID = UUID()
        let createdAt = Date(timeIntervalSince1970: 1_700_000_000)
        let followUpAt = createdAt.addingTimeInterval(100)
        let created = ObservationHistoryEvent(
            timestamp: createdAt, kind: .created,
            afterValue: "Initial crack", shotID: firstShotID
        )
        let duplicateCapture = ObservationHistoryEvent(
            timestamp: createdAt, kind: .captured, shotID: firstShotID
        )
        let followUp = ObservationHistoryEvent(
            timestamp: followUpAt, kind: .retake,
            shotID: followUpShotID
        )
        let reason = ObservationHistoryEvent(
            timestamp: followUpAt.addingTimeInterval(1),
            kind: .reasonUpdated, beforeValue: "Initial crack",
            afterValue: "Crack widened", shotID: followUpShotID
        )
        let observation = Observation(
            propertyID: UUID(), statement: "Initial crack", status: .active,
            priority: "medium", trade: " masonry ",
            currentReason: "Crack widened",
            historyEvents: [followUp, reason, duplicateCapture, created]
        )
        let result = projector.project(
            observation: observation, preferredTrades: ["Masonry"]
        )
        XCTAssertEqual(result.priority, "Medium")
        XCTAssertEqual(result.trade, "Masonry")
        XCTAssertEqual(result.currentReason, "Crack widened")
        XCTAssertEqual(result.events.map(\.title), ["Follow-Up Captured", "Created"])
        XCTAssertEqual(result.events.first?.previousReason, "Initial crack")
        XCTAssertEqual(result.events.first?.currentReason, "Crack widened")
        XCTAssertEqual(result.events.last?.currentReason, "Initial crack")
    }

    func testRepeatedReasonEditsForOnePhotoUseLatestWithoutCrashing() {
        let shotID = UUID(), at = Date(timeIntervalSince1970: 1_700_000_000)
        let capture = ObservationHistoryEvent(
            timestamp: at, kind: .captured, shotID: shotID
        )
        let earlier = ObservationHistoryEvent(
            timestamp: at.addingTimeInterval(1), kind: .reasonUpdated,
            beforeValue: "A", afterValue: "B", shotID: shotID
        )
        let later = ObservationHistoryEvent(
            timestamp: at.addingTimeInterval(2), kind: .reasonUpdated,
            beforeValue: "B", afterValue: "C", shotID: shotID
        )
        let observation = Observation(
            propertyID: UUID(), statement: "A", status: .active,
            historyEvents: [later, capture, earlier]
        )
        let result = projector.project(observation: observation, preferredTrades: [])
        XCTAssertEqual(result.events.count, 1)
        XCTAssertEqual(result.events[0].previousReason, "B")
        XCTAssertEqual(result.events[0].currentReason, "C")
    }

    func testReasonEditWithoutPhotoAppearsAfterCreatedEvent() {
        let createdAt = Date(timeIntervalSince1970: 1_700_000_000)
        let created = ObservationHistoryEvent(
            timestamp: createdAt, kind: .created,
            afterValue: "Replay Test"
        )
        let edited = ObservationHistoryEvent(
            timestamp: createdAt.addingTimeInterval(60),
            kind: .reasonUpdated,
            beforeValue: "Replay Test",
            afterValue: "2.0 Flag Edit Test",
            field: "reason"
        )
        let observation = Observation(
            propertyID: UUID(), statement: "2.0 Flag Edit Test",
            currentReason: "2.0 Flag Edit Test",
            historyEvents: [edited, created]
        )
        let result = projector.project(observation: observation, preferredTrades: [])
        XCTAssertEqual(result.events.map(\.title), ["Reason Updated", "Created"])
        XCTAssertEqual(result.events[0].previousReason, "Replay Test")
        XCTAssertEqual(result.events[0].currentReason, "2.0 Flag Edit Test")
    }

    func testEmptyHistoryKeepsReasonAndNoEvents() {
        let observation = Observation(
            propertyID: UUID(), statement: "Loose rail", status: .active
        )
        let result = projector.project(observation: observation, preferredTrades: [])
        XCTAssertEqual(result.currentReason, "Loose rail")
        XCTAssertTrue(result.events.isEmpty)
        XCTAssertTrue(result.priority.isEmpty)
        XCTAssertTrue(result.trade.isEmpty)
    }
}

final class IssueHistoryExportMapperTests: XCTestCase {
    func testReasonEditPreservesAuditIdentityAndReportFields() {
        let sessionID = UUID()
        let shotID = UUID()
        let event = ObservationHistoryEvent(
            timestamp: Date(timeIntervalSince1970: 1_700_000_000), sessionID: sessionID,
            kind: .reasonUpdated, beforeValue: "Old reason", afterValue: "New reason",
            field: "reason", shotID: shotID
        )
        let observation = Observation(propertyID: UUID(), statement: "New reason")

        let mapped = IssueHistoryExportMapper().exportHistoryEvent(event, observation: observation)

        XCTAssertEqual(mapped.id, event.id)
        XCTAssertEqual(mapped.timestamp, event.timestamp)
        XCTAssertEqual(mapped.sessionId, sessionID)
        XCTAssertEqual(mapped.type, "reason_updated")
        XCTAssertEqual(mapped.details, [
            "field": "reason", "oldReason": "Old reason",
            "newReason": "New reason", "shotId": shotID.uuidString
        ])
    }
}
