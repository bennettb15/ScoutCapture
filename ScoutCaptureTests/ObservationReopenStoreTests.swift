import XCTest
@testable import ScoutCapture

private final class RecordingObservationReopenStore: ObservationReopenPersisting {
    private(set) var reopenedID: UUID?

    func reopen(
        propertyID: UUID, sessionID: UUID, observationID: UUID,
        historyEvent: ObservationHistoryEvent
    ) throws -> Observation {
        reopenedID = observationID
        return Observation(id: observationID, propertyID: propertyID, sessionID: sessionID)
    }
}

@MainActor
final class ObservationReopenStoreTests: XCTestCase {
    func testReopenPersistsIssueAndLinkedSessionMetadata() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("ObservationReopen-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = LocalStore(testStorageRootURL: root)
        let organization = try store.createOrganization(Organization(name: "Reopen Org"))
        let property = try store.createProperty(Property(orgId: organization.id, name: "Reopen Test"))
        let session = try store.upsertSession(Session(propertyID: property.id))
        try store.ensureSessionMetadata(for: session)
        let shotID = UUID()
        let issue = try store.createObservation(Observation(
            propertyID: property.id, sessionID: session.id,
            statement: "Crack", status: .resolved,
            linkedShotID: shotID, resolvedInSessionID: session.id,
            trade: "Masonry", currentReason: "Crack"
        ))
        let event = ObservationHistoryEvent(
            timestamp: Date(), sessionID: session.id, kind: .reopened,
            beforeValue: "resolved", afterValue: "active", field: "status", shotID: shotID
        )

        let reopened = try LocalObservationReopenStore(store: store).reopen(
            propertyID: property.id, sessionID: session.id,
            observationID: issue.id, historyEvent: event
        )

        XCTAssertEqual(reopened.status, .active)
        XCTAssertNil(reopened.resolvedInSessionID)
        XCTAssertEqual(reopened.updatedInSessionID, session.id)
        XCTAssertTrue(reopened.historyEvents.contains(event))
        XCTAssertEqual(
            try store.fetchObservations(propertyID: property.id).first?.status, .active
        )
        XCTAssertTrue(
            try store.loadSessionMetadata(propertyID: property.id, sessionID: session.id)
                .issues.contains(where: { $0.issueID == issue.id })
        )

        let injected = RecordingObservationReopenStore()
        let app = AppState(
            localStore: store, observationReopenStore: injected,
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }
        _ = try app.makeObservationReopenStore().reopen(
            propertyID: property.id, sessionID: session.id,
            observationID: issue.id, historyEvent: event
        )
        XCTAssertEqual(injected.reopenedID, issue.id)
    }
}
