import XCTest
@testable import ScoutCapture

@MainActor
final class CaptureDeletionPolicyTests: XCTestCase {
    private let property = UUID(), org = UUID(), session = UUID(), user = UUID()

    private func policy(_ phase: PropertyStatusPhase, device: String = "phone",
                        actor: UUID? = nil, moved: Bool = false, local: Bool = true,
                        busy: Bool = false) -> CaptureDeletionPolicy {
        let record = PropertyStatusSnapshot(propertyID: property, orgID: org, status: phase,
            activeSessionID: nil, draftSessionID: phase == .draft ? (moved ? UUID() : session) : nil,
            pendingExportSessionID: nil, lastExportedSessionID: nil, ownerUserID: nil,
            ownerDeviceID: device, heartbeatAt: nil, updatedAt: Date(), updatedBy: actor ?? user,
            statusReason: nil, revision: 1)
        let summary = FastRuntimeSavedDraftSummary(propertyID: property, sessionID: session,
            orgID: org, sessionType: .fullDocumentation, ownerUserID: user, ownerEmail: nil,
            ownerDeviceID: "phone", createdAt: Date(), updatedAt: Date(), photoCount: 2,
            lastLocationMode: nil, lastMetadataContext: nil, draftRootPath: "/draft", metadataPath: "/draft/meta")
        return CaptureDeletionPolicy.resolve(status: record, local: local ? summary : nil,
            orgID: org, userID: user, deviceID: "phone", busy: busy)
    }

    func testOnlyMatchingSavedVisitOffersDiscard() {
        XCTAssertEqual(policy(.draft), .discard(session))
        XCTAssertEqual(policy(.draft, device: "other"), .protected)
        XCTAssertEqual(policy(.draft, actor: UUID()), .protected)
        XCTAssertEqual(policy(.draft, moved: true), .protected)
        XCTAssertEqual(policy(.draft, local: false), .protected)
        XCTAssertEqual(policy(.draft, busy: true), .protected)
    }

    func testOnlyInactivePropertiesOfferDelete() {
        for phase in [PropertyStatusPhase.occupied, .pendingExport, .draft] {
            XCTAssertEqual(policy(phase, local: false), .protected)
        }
        XCTAssertEqual(policy(.idle), .protected)
        XCTAssertEqual(policy(.idle, local: false), .deleteProperty)
        XCTAssertEqual(policy(.exported, local: false), .deleteProperty)
        XCTAssertEqual(policy(.idle, local: false, busy: true), .protected)
    }
}
